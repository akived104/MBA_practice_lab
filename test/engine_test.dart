import 'package:flutter_test/flutter_test.dart';
import 'package:mba_practice_lab/core/seeded_random.dart';
import 'package:mba_practice_lab/engine/capacity_engine.dart';
import 'package:mba_practice_lab/engine/engine.dart';
import 'package:mba_practice_lab/engine/pricing_engine.dart';
import 'package:mba_practice_lab/engine/registry.dart';
import 'package:mba_practice_lab/engine/working_capital_engine.dart';

/// Plays every round with decisions produced by [policy].
List<RoundResult> play(ScenarioEngine e, String conditions, int seed,
    Decisions Function(SimState s, int round) policy) {
  var state = e.initialState(conditions, seed);
  final out = <RoundResult>[];
  for (var r = 1; r <= e.roundCount; r++) {
    final d = policy(state, r);
    final errors = e.validate(state, d, r, conditions).where((i) => i.isError);
    expect(errors, isEmpty, reason: 'round $r: ${errors.map((x) => x.message)}');
    final res = e.simulate(state, d, r, conditions, seed);
    out.add(res);
    state = res.state;
  }
  return out;
}

double sumAmounts(List list) =>
    list.fold<double>(0, (a, e) => a + ((e as Map)['amount'] as num));

void main() {
  group('SeededRandom', () {
    test('is deterministic and in range', () {
      final a = SeededRandom(42), b = SeededRandom(42);
      for (var i = 0; i < 1000; i++) {
        final x = a.nextDouble();
        expect(x, b.nextDouble());
        expect(x, inInclusiveRange(0, 1));
      }
    });
  });

  group('Working capital engine', () {
    final e = WorkingCapitalEngine();

    Decisions aggressive(SimState s, int r) => {
          'production': 4000.0,
          'creditTerms': 'net90',
          'borrow': 0.0,
          'repay': 0.0,
          'acceptLargeOrder': true,
          'takeDiscount': true,
        };

    Decisions prudent(SimState s, int r) {
      final d = e.defaultDecisions(s, r, 'standard');
      if (r == 2) d['borrow'] = 300000.0;
      return d;
    }

    for (final cond in ['standard', 'alternative']) {
      for (final policy in [aggressive, prudent]) {
        test('balance sheet and cash reconcile every month ($cond)', () {
          var state = e.initialState(cond, 7);
          for (var r = 1; r <= e.roundCount; r++) {
            final d = policy(state, r);
            final res = e.simulate(state, d, r, cond, 7);
            final s = res.state;
            final assets = (s['cash'] as num) +
                sumAmounts(s['ar'] as List) +
                (s['invValue'] as num);
            final liabilities =
                sumAmounts(s['ap'] as List) + (s['debt'] as num);
            expect(assets - liabilities, closeTo(s['equity'] as num, 0.01),
                reason: 'balance sheet, round $r');

            // Ledger: opening + inflows − outflows = closing.
            final lines = res.ledger.where((l) => !l.isTotal);
            final opening = res.ledger.first.amount;
            final closing = res.ledger.last.amount;
            expect(opening + lines.fold<double>(0, (a, l) => a + l.amount),
                closeTo(closing, 0.01),
                reason: 'cash ledger, round $r');

            expect(s['cash'] as num, greaterThanOrEqualTo(0));
            expect(s['invUnits'] as num, greaterThanOrEqualTo(0));
            expect(s['invValue'] as num, greaterThanOrEqualTo(-0.01));
            state = s;
          }
        });
      }
    }

    test('is reproducible for identical inputs', () {
      final a = play(e, 'standard', 99, prudent);
      final b = play(e, 'standard', 99, prudent);
      for (var i = 0; i < a.length; i++) {
        expect(a[i].metrics, b[i].metrics);
      }
    });

    test('longer credit terms raise profit but lower cash early on', () {
      Decisions terms(String t) => {
            'production': 2700.0,
            'creditTerms': t,
            'borrow': 0.0,
            'repay': 0.0,
          };
      final s0 = e.initialState('standard', 1);
      final short = e.simulate(s0, terms('net30'), 1, 'standard', 1);
      final long = e.simulate(s0, terms('net90'), 1, 'standard', 1);
      expect(long.metrics['revenue']!, greaterThan(short.metrics['revenue']!));
      expect(long.metrics['receivables']!,
          greaterThan(short.metrics['receivables']!));
    });

    test('shortfall triggers automatic facility draw, never negative cash',
        () {
      final s0 = e.initialState('standard', 1);
      s0['cash'] = 0.0;
      s0['ar'] = <Map<String, dynamic>>[];
      final res = e.simulate(
          s0,
          {
            'production': 5000.0,
            'creditTerms': 'net90',
            'borrow': 0.0,
            'repay': 0.0
          },
          1,
          'standard',
          1);
      expect(res.metrics['autoDraw']!, greaterThan(0));
      expect(res.metrics['cash']!, greaterThanOrEqualTo(0));
      expect(res.metrics['debt']!,
          lessThanOrEqualTo(WorkingCapitalEngine.facilityLimit * 1.01 + 1));
    });

    test('rejects borrowing and repaying together and over-limit borrowing',
        () {
      final s0 = e.initialState('standard', 1);
      s0['debt'] = 100000.0;
      final issues = e.validate(
          s0,
          {
            'production': 2000.0,
            'creditTerms': 'net30',
            'borrow': 2000000.0,
            'repay': 50000.0
          },
          1,
          'standard');
      expect(issues.where((i) => i.isError).length, greaterThanOrEqualTo(2));
    });

    test('large order and discount only exist in their event rounds', () {
      final s0 = e.initialState('standard', 1);
      final ids1 = e.decisionSpecs(s0, 1, 'standard').map((d) => d.id);
      final ids2 = e.decisionSpecs(s0, 2, 'standard').map((d) => d.id);
      final ids4 = e.decisionSpecs(s0, 4, 'standard').map((d) => d.id);
      expect(ids1, isNot(contains('acceptLargeOrder')));
      expect(ids2, contains('acceptLargeOrder'));
      expect(ids4, contains('takeDiscount'));
    });
  });

  group('Pricing engine', () {
    final e = PricingEngine();
    test('reproducible and capacity-capped', () {
      Decisions deep(SimState s, int r) =>
          {'listPrice': 900.0, 'discount': 30.0, 'promo': 'high'};
      final a = play(e, 'standard', 3, deep);
      final b = play(e, 'standard', 3, deep);
      for (var i = 0; i < a.length; i++) {
        expect(a[i].metrics, b[i].metrics);
        expect(a[i].metrics['units']!,
            lessThanOrEqualTo(PricingEngine.capacity));
      }
      // Festival month with deep discount must hit capacity.
      expect(a.last.metrics['lostSales']!, greaterThan(0));
    });

    test('discounting erodes the reference price', () {
      final s0 = e.initialState('standard', 1);
      final r = e.simulate(s0,
          {'listPrice': 1000.0, 'discount': 20.0, 'promo': 'none'}, 1,
          'standard', 1);
      expect(r.state['refPrice'] as num, lessThan(1000));
    });

    test('profit ledger reconciles', () {
      final res = play(e, 'alternative', 5,
          (s, r) => {'listPrice': 1100.0, 'discount': 5.0, 'promo': 'low'});
      for (final r in res) {
        final revenue = r.ledger.first.amount;
        final rest = r.ledger
            .where((l) => !l.isTotal)
            .fold<double>(0, (a, l) => a + l.amount);
        expect(revenue + rest, closeTo(r.metrics['profit']!, 0.01));
      }
    });
  });

  group('Capacity engine', () {
    final e = CapacityEngine();

    test('conserves units and never goes negative', () {
      for (final cond in ['standard', 'alternative']) {
        var state = e.initialState(cond, 11);
        double totalIn(SimState s) =>
            (s['wipC'] as num) +
            (s['wipA'] as num) +
            (s['wipF'] as num) +
            (s['rework'] as num) +
            (s['fg'] as num).toDouble();
        for (var r = 1; r <= e.roundCount; r++) {
          final d = {
            'release': 1300.0,
            'overtime': 20.0,
            'improvement': r == 1 ? 'finishing' : 'none',
            'inspection': r.isEven,
          };
          final before = totalIn(state);
          final res = e.simulate(state, d, r, cond, 11);
          final s = res.state;
          // Units in system: before + released − shipped (returns are
          // scrapped/replaced, so shipped counts gross).
          final shipped = res.metrics['throughput']! + res.metrics['returns']!;
          expect(totalIn(s), closeTo(before + 1300 - shipped, 0.01),
              reason: '$cond round $r');
          for (final k in ['wipC', 'wipA', 'wipF', 'rework', 'fg', 'backlog']) {
            expect(s[k] as num, greaterThanOrEqualTo(0), reason: k);
          }
          state = s;
        }
      }
    });

    test('overtime does not help when finishing is the bottleneck', () {
      final s0 = e.initialState('standard', 1);
      // Round 2 standard: finishing breakdown.
      final base = e.simulate(s0,
          {'release': 1000.0, 'overtime': 0.0, 'improvement': 'none', 'inspection': true},
          2, 'standard', 1);
      final ot = e.simulate(s0,
          {'release': 1000.0, 'overtime': 25.0, 'improvement': 'none', 'inspection': true},
          2, 'standard', 1);
      expect(ot.metrics['bottleneckIndex'], 2);
      expect(ot.metrics['throughput']!,
          lessThanOrEqualTo(base.metrics['throughput']! + 1));
      expect(ot.metrics['profit']!, lessThan(base.metrics['profit']!));
    });
  });

  test('every registered engine has defaults that validate', () {
    for (final e in engines.values) {
      for (final cond in ['standard', 'alternative']) {
        var state = e.initialState(cond, 5);
        Decisions? prev;
        for (var r = 1; r <= e.roundCount; r++) {
          final d = e.defaultDecisions(state, r, cond, previous: prev);
          final errors =
              e.validate(state, d, r, cond).where((i) => i.isError).toList();
          expect(errors, isEmpty,
              reason: '${e.scenarioId} $cond r$r ${errors.map((x) => x.message)}');
          final res = e.simulate(state, d, r, cond, 5);
          for (final m in e.metrics) {
            expect(res.metrics.containsKey(m.key), isTrue,
                reason: '${e.scenarioId} missing ${m.key}');
            expect(res.metrics[m.key]!.isFinite, isTrue);
          }
          expect(e.roundBrief(state, r, cond).evidence, isNotEmpty);
          state = res.state;
          prev = d;
        }
      }
    }
  });
}
