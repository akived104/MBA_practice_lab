import 'package:flutter_test/flutter_test.dart';
import 'package:mba_practice_lab/core/format.dart';
import 'package:mba_practice_lab/engine/engine.dart';
import 'package:mba_practice_lab/engine/ev_turnaround_engine.dart';

final e = EvTurnaroundEngine();

List<RoundResult> play(String conditions, int seed,
    Decisions Function(SimState s, int round) pick) {
  var s = e.initialState(conditions, seed);
  final out = <RoundResult>[];
  for (var r = 1; r <= e.roundCount; r++) {
    final d = {...e.defaultDecisions(s, r, conditions), ...pick(s, r)};
    final errors = e.validate(s, d, r, conditions).where((i) => i.isError);
    expect(errors, isEmpty, reason: 'round $r: ${errors.map((x) => x.message)}');
    final res = e.simulate(s, d, r, conditions, seed);
    out.add(res);
    s = res.state;
  }
  return out;
}

String line(List<RoundResult> rs) => rs
    .map((r) => 'P ${formatCrore(r.metrics['profit']!)} C ${formatCrore(r.metrics['cash']!)} '
        'D ${formatCrore(r.metrics['debt']!)} sold ${r.metrics['unitsSold']!.round()} '
        'dem ${r.metrics['demand']!.round()} inv ${r.metrics['inventory']!.round()} DQ ${r.metrics['decisionQuality']!.round()}')
    .join('\n');

void main() {
  test('EV turnaround is deterministic and never blocks a round', () {
    final a = play('standard', 7, (s, r) => {});
    final b = play('standard', 7, (s, r) => {});
    expect(a.map((r) => r.metrics), b.map((r) => r.metrics));
  });

  test('strategies produce sensible, different outcomes', () {
    final passive = play('standard', 7, (s, r) => {});
    final discounter = play('standard', 7, (s, r) => {
          'price': 88000.0,
          'marketing': 3 * crore,
          'production': 6000.0,
          'packs': 7000.0,
          'supplier': 'import',
          'fleetDeal': 'accept',
        });
    final balanced = play('standard', 7, (s, r) => {
          'price': r == 1 ? 104000.0 : 99000.0,
          'marketing': 1.5 * crore,
          'segment': 'mass',
          'production': r == 1 ? 1500.0 : r == 4 ? 6000.0 : 3500.0,
          'packs': r == 1 ? 1000.0 : r == 4 ? 5000.0 : 3500.0,
          'supplier': 'dual',
          'capital': r == 2 ? 'costdown' : 'none',
          'fleetDeal': 'decline',
        });
    final premium = play('standard', 7, (s, r) => {
          'price': 130000.0,
          'segment': 'premium',
          'marketing': 2 * crore,
          'production': r == 1 ? 0.0 : 2000.0,
          'packs': r == 1 ? 0.0 : 2000.0,
          'capital': r == 1 ? 'rnd' : 'none',
        });
    // ignore: avoid_print
    print('PASSIVE\n${line(passive)}\nDISCOUNTER\n${line(discounter)}\n'
        'BALANCED\n${line(balanced)}\nPREMIUM\n${line(premium)}');
    double dq(List<RoundResult> rs) =>
        rs.map((r) => r.metrics['decisionQuality']!).reduce((a, b) => a + b) /
        rs.length;
    expect(dq(balanced), greaterThan(dq(discounter)));
    for (final rs in [passive, discounter, balanced, premium]) {
      for (final r in rs) {
        for (final k in ['dqFinancial', 'dqMarket', 'dqOperations', 'dqStrategy', 'dqRisk']) {
          expect(r.metrics[k], inInclusiveRange(0, 100), reason: k);
        }
      }
    }
  });

  test('alternative conditions draw a bounded, seeded event order', () {
    final orders = <String>{};
    for (var seed = 1; seed < 40; seed++) {
      final s = e.initialState('alternative', seed);
      final ev = (s['events'] as List).cast<Map>();
      expect(ev.first['type'], 'baseline');
      expect(ev.last['type'], 'cashPressure');
      expect(ev.map((x) => x['type']).toSet(), hasLength(5));
      orders.add(ev.map((x) => x['type']).join(','));
      expect(e.initialState('alternative', seed)['events'], s['events']);
    }
    expect(orders.length, greaterThan(2));
  });
}
