import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../../engine/engine.dart';
import '../../engine/registry.dart';
import '../store_scope.dart';
import '../widgets/common.dart';
import '../widgets/session_views.dart';
import '../widgets/trend_chart.dart';
import 'session_summary_screen.dart' show conditionLabelFor;

/// Replay comparison (Module G): decision differences, outcome differences,
/// changed assumptions, trade-offs and the limits of the comparison.
class CompareScreen extends StatelessWidget {
  const CompareScreen({super.key, required this.aId, required this.bId});

  /// [aId] is the earlier attempt, [bId] the later one.
  final String aId;
  final String bId;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    var a = store.session(aId);
    var b = store.session(bId);
    if (a == null || b == null) {
      return const Scaffold(body: Center(child: Text('Session not found')));
    }
    if (a.createdAt.isAfter(b.createdAt)) {
      final tmp = a;
      a = b;
      b = tmp;
    }
    final engine = engineFor(a.scenarioId);
    final sameConditions = a.conditions == b.conditions && a.seed == b.seed;
    final rounds = a.rounds.length < b.rounds.length
        ? a.rounds.length
        : b.rounds.length;
    final prefs = store.profile?.accessibility ?? const AccessibilityPrefs();
    final fa = finalMetrics(a), fb = finalMetrics(b);
    final heads = headlineMetrics(a.scenarioId);
    final better = <String>[], worse = <String>[];
    for (final m in heads) {
      final d = (fb[m.key] ?? 0) - (fa[m.key] ?? 0);
      if (d.abs() < 1e-6) continue;
      ((d > 0) == m.higherIsBetter ? better : worse).add(m.label.toLowerCase());
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Compare attempts')),
      body: PageBody(
        children: [
          SectionCard(
            title: 'What is being compared',
            child: Column(
              children: [
                InfoRow('Attempt A', '${conditionLabelFor(a)} · seed ${a.seed}'),
                InfoRow('Attempt B', '${conditionLabelFor(b)} · seed ${b.seed}'),
              ],
            ),
          ),
          SectionCard(
            title: 'Limits of this comparison',
            child: Text(sameConditions
                ? 'Both attempts faced the same events and the same seeded '
                    'variation, so differences in outcomes come from your '
                    'decisions within this model. Even so, one replay does not '
                    'prove a strategy is universally better: the model is '
                    'simplified, and a different situation could favour a '
                    'different approach.'
                : 'The attempts faced different conditions. Outcome '
                    'differences mix the effect of your strategy with the '
                    'effect of the conditions, so treat them as a test of '
                    'robustness rather than proof that one strategy is better.'),
          ),
          SectionCard(
            title: 'Decision differences',
            child: DataTableView([
              [engine.roundUnit, 'Decision', 'A', 'B'],
              for (var r = 1; r <= rounds; r++)
                for (final spec in _specsFor(engine, a, r))
                  if (_differs(spec, a.rounds[r - 1].decisions[spec.id],
                      b.rounds[r - 1].decisions[spec.id]))
                    [
                      '$r',
                      spec.label,
                      formatDecision(spec, a.rounds[r - 1].decisions[spec.id]),
                      formatDecision(spec, b.rounds[r - 1].decisions[spec.id]),
                    ],
            ]),
          ),
          SectionCard(
            title: 'Outcome differences',
            child: Column(
              children: [
                DataTableView([
                  ['Indicator', 'A', 'B', 'Change'],
                  for (final m in heads)
                    [
                      m.label,
                      formatMetric(m.format, fa[m.key] ?? 0),
                      formatMetric(m.format, fb[m.key] ?? 0),
                      formatMetric(m.format, (fb[m.key] ?? 0) - (fa[m.key] ?? 0)),
                    ],
                ]),
                const SizedBox(height: 12),
                for (final m in heads.take(2))
                  TrendChart(
                    title: m.label,
                    format: m.format,
                    preferTable: prefs.preferTables,
                    points: [
                      for (final r in b.rounds)
                        ('${engine.roundUnit[0]}${r.round}',
                            r.result.metrics[m.key] ?? 0)
                    ],
                    comparison: [
                      for (final r in a.rounds)
                        ('${engine.roundUnit[0]}${r.round}',
                            r.result.metrics[m.key] ?? 0)
                    ],
                    comparisonLabel: 'Attempt A',
                  ),
              ],
            ),
          ),
          SectionCard(
            title: 'Trade-offs',
            child: Text(better.isEmpty && worse.isEmpty
                ? 'Headline outcomes were the same.'
                : [
                    if (better.isNotEmpty)
                      'Attempt B improved ${better.join(', ')}.',
                    if (worse.isNotEmpty)
                      'It did so at the expense of ${worse.join(', ')}.',
                    if (better.isNotEmpty && worse.isNotEmpty)
                      'Which balance is right depends on the objective you set '
                          '— compare your plans below.',
                  ].join(' ')),
          ),
          SectionCard(
            title: 'Changed assumptions',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InfoRow('Plan A', a.plan.assumptions),
                InfoRow('Plan B', b.plan.assumptions),
                const Divider(),
                for (var r = 1; r <= rounds; r++)
                  if (a.rounds[r - 1].journal.assumptions.trim() !=
                      b.rounds[r - 1].journal.assumptions.trim()) ...[
                    Text('${engine.roundUnit} $r',
                        style: Theme.of(context).textTheme.titleSmall),
                    InfoRow('A assumed', a.rounds[r - 1].journal.assumptions),
                    InfoRow('B assumed', b.rounds[r - 1].journal.assumptions),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<DecisionSpec> _specsFor(ScenarioEngine e, SimSession s, int round) {
    final before =
        round == 1 ? s.initialState : s.rounds[round - 2].result.state;
    return e.decisionSpecs(before, round, s.conditions);
  }

  bool _differs(DecisionSpec spec, Object? x, Object? y) {
    if (x is num && y is num) return (x - y).abs() > 1e-6;
    return x != y;
  }
}
