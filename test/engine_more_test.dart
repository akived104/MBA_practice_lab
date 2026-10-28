import 'package:flutter_test/flutter_test.dart';
import 'package:mba_practice_lab/content/catalog.dart';
import 'package:mba_practice_lab/engine/engine.dart';
import 'package:mba_practice_lab/engine/erp_engine.dart';
import 'package:mba_practice_lab/engine/expansion_engine.dart';
import 'package:mba_practice_lab/engine/launch_engine.dart';
import 'package:mba_practice_lab/engine/negotiation_engine.dart';
import 'package:mba_practice_lab/engine/registry.dart';
import 'package:mba_practice_lab/engine/startup_engine.dart';
import 'package:mba_practice_lab/engine/supply_chain_engine.dart';
import 'package:mba_practice_lab/engine/team_engine.dart';

/// Plays every round with default decisions, optionally adjusted.
List<RoundResult> playDefaults(ScenarioEngine e, String c, int seed,
    [void Function(Decisions d, SimState s, int round)? tweak]) {
  var s = e.initialState(c, seed);
  Decisions? prev;
  final out = <RoundResult>[];
  for (var r = 1; r <= e.roundCount; r++) {
    final d = e.defaultDecisions(s, r, c, previous: prev);
    tweak?.call(d, s, r);
    final errors = e.validate(s, d, r, c).where((i) => i.isError);
    expect(errors, isEmpty,
        reason: '${e.scenarioId} round $r: ${errors.map((i) => i.message)}');
    expect(e.roundBrief(s, r, c).evidence, isNotEmpty);
    final res = e.simulate(s, d, r, c, seed);
    out.add(res);
    s = res.state;
    prev = d;
  }
  return out;
}

double _sum(Map m) =>
    m.values.fold<double>(0, (a, v) => a + (v as num).toDouble());

void main() {
  group('Every engine', () {
    for (final e in engines.values) {
      for (final c in ['standard', 'alternative']) {
        test('${e.scenarioId} ($c): plays, is deterministic, reports all '
            'metrics', () {
          final a = playDefaults(e, c, 11);
          final b = playDefaults(e, c, 11);
          for (var i = 0; i < a.length; i++) {
            expect(a[i].metrics, b[i].metrics);
            for (final m in e.metrics) {
              final v = a[i].metrics[m.key];
              expect(v, isNotNull, reason: '${m.key} round ${i + 1}');
              expect(v!.isFinite, isTrue, reason: '${m.key} round ${i + 1}');
            }
            expect(a[i].outcome, isNotEmpty);
            expect(a[i].concept, isNotEmpty);
            for (final f in a[i].concept) {
              if (f.conceptId != null) {
                expect(conceptById(f.conceptId!), isNotNull,
                    reason: f.conceptId);
              }
            }
            if (e.ledgerTitle == 'Cash reconciliation') {
              final l = a[i].ledger;
              final flows = l
                  .where((x) => !x.isTotal)
                  .fold<double>(0, (s, x) => s + x.amount);
              expect(l.first.amount + flows, closeTo(l.last.amount, 0.01),
                  reason: 'cash ledger round ${i + 1}');
            }
          }
          expect(e.metrics.any((m) => m.key == e.predictionMetric), isTrue);
        });
      }
      test('${e.scenarioId} has catalog content', () {
        final info = scenarioById(e.scenarioId);
        expect(info.readinessCheck, isNotEmpty);
        for (final id in info.conceptIds) {
          expect(conceptById(id), isNotNull, reason: id);
        }
        expect(diagnostics[info.subjectId], isNotNull,
            reason: info.subjectId);
        for (final spec in e.decisionSpecs(
            e.initialState('standard', 1), 1, 'standard')) {
          if (spec.concept.isNotEmpty) {
            expect(conceptById(spec.concept), isNotNull, reason: spec.concept);
          }
        }
      });
    }
  });

  group('Run the Company (ERP)', () {
    final e = ErpEngine();
    test('balance sheet balances every month, with expediting and a bulk '
        'order', () {
      var s = e.initialState('standard', 5);
      for (var r = 1; r <= e.roundCount; r++) {
        final d = e.defaultDecisions(s, r, 'standard');
        d['prodClassic'] = 4000.0;
        d['expedite'] = r.isEven;
        d['acceptBulk'] = true;
        d['order_protein'] = 0.0;
        final res = e.simulate(s, d, r, 'standard', 5);
        s = res.state;
        final assets = (s['cash'] as num) +
            (s['ar'] as num) +
            _sum(s['rmValue'] as Map) +
            _sum(s['fgValue'] as Map);
        final claims = (s['ap'] as num) + (s['loan'] as num);
        expect(assets - claims, closeTo(s['equity'] as num, 0.5),
            reason: 'month $r');
      }
    });

    test('a material shortage scales production down unless expedited', () {
      final s = e.initialState('standard', 1);
      final d = e.defaultDecisions(s, 1, 'standard');
      d['prodClassic'] = 4500.0;
      d['prodProtein'] = 1500.0;
      // Nut mix available: 1,200 + 1,000 = 2,200 kg; plan needs 1,800.
      // Protein blend: 900 + 800 = 1,700 kg; plan needs 900. Oats: 7,000
      // vs 6,600 — all fine, so force a shortage via packaging.
      (s['onOrder'] as Map)['pack'] = {'qty': 0.0, 'cost': 60.0};
      final short = e.simulate(s, d, 1, 'standard', 1);
      expect(short.metrics['productionScale'], lessThan(1));
      d['expedite'] = true;
      final fixed = e.simulate(s, d, 1, 'standard', 1);
      expect(fixed.metrics['productionScale'], 1);
      expect(fixed.metrics['expediteCost'], greaterThan(0));
    });

    test('capacity is enforced', () {
      final s = e.initialState('standard', 1);
      final d = e.defaultDecisions(s, 1, 'standard');
      d['prodClassic'] = 5000.0;
      d['prodProtein'] = 2000.0;
      expect(e.validate(s, d, 1, 'standard').any((i) => i.isError), isTrue);
    });
  });

  group('Fund the Expansion', () {
    final e = ExpansionEngine();
    test('both projects have positive planned NPV; the shock lowers it', () {
      for (final p in ExpansionEngine.projects.keys) {
        expect(e.npv(p), greaterThan(0), reason: p);
        expect(e.npv(p, shock: 0.3), lessThan(e.npv(p)));
      }
    });

    test('debt raises EPS versus equity funding, and a buyback cuts shares',
        () {
      double epsWith(double debtShare) => playDefaults(e, 'standard', 3,
              (d, s, r) {
            if (r == 1) {
              d['project'] = 'labs';
              d['debtShare'] = debtShare;
              d['useCash'] = 0.0;
            }
          }).first.metrics['eps']!;
      expect(epsWith(100), greaterThan(epsWith(0)));

      final res = playDefaults(e, 'standard', 3, (d, s, r) {
        if (r == 4) {
          d['surplusUse'] = 'buyback';
          d['surplusAmount'] = 5000000.0;
        }
      });
      expect(res.last.state['shares'],
          lessThan(ExpansionEngine.startShares));
    });
  });

  group('Demand Shock', () {
    final e = SupplyChainEngine();
    test('regular orders arrive after two weeks', () {
      var s = e.initialState('standard', 1);
      final d = {'orderRegular': 777.0, 'orderExpress': 0.0, 'sharePos': true};
      final r1 = e.simulate(s, d, 1, 'standard', 1);
      final pipe = (r1.state['pipeline'] as List).cast<Map>();
      expect(pipe.any((p) => p['week'] == 3 && p['qty'] == 777.0), isTrue);
    });

    test('data sharing avoids the supplier delay', () {
      double fill(bool pos) => playDefaults(e, 'standard', 2, (d, s, r) {
            if (r == 1) d['sharePos'] = pos;
          })[3]
              .metrics['fillRate']!;
      expect(fill(true), greaterThan(fill(false)));
    });
  });

  group('Launch on a Limited Budget', () {
    final e = LaunchEngine();
    test('spending over budget is an error', () {
      final s = e.initialState('standard', 1);
      final d = e.defaultDecisions(s, 1, 'standard');
      for (final c in LaunchEngine.channels) {
        d['spend_$c'] = 400000.0;
      }
      expect(e.validate(s, d, 1, 'standard').any((i) => i.isError), isTrue);
    });

    test('a channel suited to the segment beats one that is not', () {
      double customers(String seg, String channel) {
        final s = e.initialState('standard', 1);
        final d = e.defaultDecisions(s, 1, 'standard');
        d['segment'] = seg;
        for (final c in LaunchEngine.channels) {
          d['spend_$c'] = c == channel ? 1000000.0 : 0.0;
        }
        return e.simulate(s, d, 1, 'standard', 1).metrics['newCustomers']!;
      }

      expect(customers('genz', 'influencer'),
          greaterThan(customers('genz', 'search')));
    });
  });

  group('Survive the Next Six Months', () {
    final e = StartupEngine();
    test('a funding round closes two months after it starts', () {
      final res = playDefaults(e, 'standard', 4, (d, s, r) {
        if (r == 1) d['startRaise'] = true;
      });
      expect(res[2].ledger.any((l) => l.label == 'Funding round closed'),
          isTrue);
      expect(res[2].metrics['founderStake'], lessThan(0.7));
    });

    test('hiring raises net burn', () {
      final s = e.initialState('standard', 1);
      final base = e.defaultDecisions(s, 1, 'standard');
      final hire = Map.of(base)..['hireEng'] = 3.0;
      expect(e.simulate(s, hire, 1, 'standard', 1).metrics['netBurn'],
          greaterThan(e.simulate(s, base, 1, 'standard', 1).metrics['netBurn']!));
    });
  });

  group('The Supplier Agreement', () {
    final e = NegotiationEngine();
    test('the trusting counter-offer creates more joint value than a '
        'price-only one', () {
      final trusting = e.counterOffer(58, true);
      final priceOnly = e.counterOffer(58, false);
      expect(e.supplierValue(trusting), greaterThanOrEqualTo(58));
      expect(e.buyerValue(trusting), greaterThan(e.buyerValue(priceOnly)));
      expect(e.buyerValue(trusting) + e.supplierValue(trusting),
          greaterThan(e.buyerValue(priceOnly) + e.supplierValue(priceOnly)));
    });

    test('an acceptable package closes the deal and later sessions manage '
        'the contract', () {
      final res = playDefaults(e, 'standard', 1, (d, s, r) {
        if (r == 1) {
          d.addAll({
            'price': '50',
            'payment': '30',
            'volume': '15',
            'lead': '7',
            'tactic': 'interests',
          });
        }
      });
      expect(res.first.metrics['agreed'], 1);
      expect(res.first.metrics['buyerPoints'], 30);
      expect(res[1].state['agreed'], isTrue);
    });
  });

  group('The Difficult Team', () {
    final e = TeamEngine();
    test('listening then private feedback builds more safety than acting '
        'then correcting publicly', () {
      double safety(String first, String second) =>
          playDefaults(e, 'standard', 9, (d, s, r) {
            if (r == 1) d['action'] = first;
            if (r == 2) d['action'] = second;
          })[1]
              .metrics['safety']!;
      expect(safety('listen', 'private'), greaterThan(safety('act', 'public')));
    });
  });
}
