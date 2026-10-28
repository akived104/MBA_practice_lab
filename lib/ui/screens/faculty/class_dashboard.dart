import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../content/catalog.dart';
import '../../../core/format.dart';
import '../../../data/models.dart';
import '../../../engine/engine.dart';
import '../../../engine/registry.dart';
import '../../store_scope.dart';
import '../../widgets/common.dart';

/// Class dashboard: decision patterns and common misconceptions, so faculty
/// can choose useful debrief topics.
class ClassDashboard extends StatefulWidget {
  const ClassDashboard({super.key});

  @override
  State<ClassDashboard> createState() => _ClassDashboardState();
}

class _ClassDashboardState extends State<ClassDashboard> {
  String _scenario = scenarios.first.id;
  String? _assignment;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final engine = engineFor(_scenario);
    final sessions = store.sessions
        .where((s) =>
            s.scenarioId == _scenario &&
            s.rounds.isNotEmpty &&
            (_assignment == null || s.assignmentId == _assignment))
        .toList();
    final demoCount = sessions.where((s) => s.demo).length;
    final completed =
        sessions.where((s) => s.status == SessionStatus.completed).toList();
    final t = Theme.of(context);

    return PageBody(
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: 280,
              child: DropdownButtonFormField<String>(
                initialValue: _scenario,
                decoration: const InputDecoration(labelText: 'Scenario'),
                items: [
                  for (final s in scenarios)
                    DropdownMenuItem(value: s.id, child: Text(s.title)),
                ],
                onChanged: (v) => setState(() {
                  _scenario = v!;
                  _assignment = null;
                }),
              ),
            ),
            SizedBox(
              width: 280,
              child: DropdownButtonFormField<String?>(
                key: ValueKey(_scenario),
                initialValue: _assignment,
                decoration: const InputDecoration(labelText: 'Assignment'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('All attempts')),
                  for (final a in store.assignments
                      .where((a) => a.scenarioId == _scenario))
                    DropdownMenuItem(value: a.id, child: Text(a.title)),
                ],
                onChanged: (v) => setState(() => _assignment = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (demoCount > 0)
          Text('Includes $demoCount generated demo attempts '
              '(Administration tab).',
              style: t.textTheme.bodySmall),
        const SizedBox(height: 8),
        if (sessions.isEmpty)
          const EmptyState(
            icon: Icons.insights,
            title: 'No attempts yet',
            message: 'Patterns appear once students have played at least one '
                'round. You can generate demo data from the Administration '
                'tab to explore the dashboard.',
          )
        else ...[
          SectionCard(
            title: 'Participation',
            child: Wrap(
              spacing: 24,
              runSpacing: 8,
              children: [
                _stat('Attempts', '${sessions.length}'),
                _stat('Completed', '${completed.length}'),
                _stat('Rounds played',
                    '${sessions.fold<int>(0, (a, s) => a + s.rounds.length)}'),
                _stat('Reflections completed',
                    formatPercent(_reflectionRate(sessions), decimals: 0)),
                _stat('Feedback challenges',
                    '${sessions.fold<int>(0, (a, s) => a + s.challenges.length)}'),
              ],
            ),
          ),
          SectionCard(
            title: 'Suggested debrief topics',
            child: BulletList(_topics(engine, sessions, completed),
                icon: Icons.record_voice_over_outlined),
          ),
          SectionCard(
            title: 'Decision patterns',
            child: DataTableView([
              [engine.roundUnit, 'Decision', 'Class pattern'],
              for (var r = 1; r <= engine.roundCount; r++)
                for (final spec in engine.decisionSpecs(
                    engine.initialState('standard', 1), r, 'standard'))
                  if (_pattern(spec, sessions, r) case final p?)
                    ['$r', spec.label, p],
            ]),
          ),
          SectionCard(
            title: 'Business outcomes (final round)',
            subtitle: 'Describe the simulated business, not student ability',
            child: DataTableView([
              ['Indicator', 'Lowest', 'Median', 'Highest'],
              for (final m in engine.metrics.where((m) => m.headline))
                _spread(m, sessions
                    .where((s) => s.rounds.length == engine.roundCount)
                    .map((s) => s.rounds.last.result.metrics[m.key] ?? 0)
                    .toList()),
            ]),
          ),
          SectionCard(
            title: 'Prediction calibration',
            child: DataTableView([
              [engine.roundUnit, 'Median error', 'Confident but off by >25%'],
              for (var r = 1; r <= engine.roundCount; r++)
                _calibration(engine, sessions, r),
            ]),
          ),
          SectionCard(
            title: 'Common misconceptions',
            subtitle: 'From reasoning feedback, transfer answers and stated '
                'assumptions',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final e in _feedbackCounts(sessions).take(6))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: CircleAvatar(radius: 14, child: Text('${e.value}')),
                    title: Text(e.key),
                  ),
                if (completed.isNotEmpty)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: const Icon(Icons.swap_horiz),
                    title: Text(
                        '${formatPercent(_transferMiss(engine, completed), decimals: 0)} '
                        'of completed attempts chose a different answer from '
                        'the model answer on the transfer question.'),
                  ),
                const Divider(),
                Text('Expected misconceptions for this scenario',
                    style: t.textTheme.titleSmall),
                BulletList(scenarioById(_scenario).misconceptions),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _stat(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: Theme.of(context).textTheme.headlineSmall),
          Text(label, style: Theme.of(context).textTheme.labelMedium),
        ],
      );

  double _reflectionRate(List<SimSession> s) {
    final rounds = s.fold<int>(0, (a, x) => a + x.rounds.length);
    final done = s.fold<int>(
        0, (a, x) => a + x.rounds.where((r) => r.post != null).length);
    return rounds == 0 ? 0 : done / rounds;
  }

  String? _pattern(DecisionSpec spec, List<SimSession> sessions, int round) {
    final values = [
      for (final s in sessions)
        if (s.rounds.length >= round && s.rounds[round - 1].decisions.containsKey(spec.id))
          s.rounds[round - 1].decisions[spec.id]
    ];
    if (values.isEmpty) return null;
    switch (spec.kind) {
      case DecisionKind.choice:
        final counts = <Object?, int>{};
        for (final v in values) {
          counts[v] = (counts[v] ?? 0) + 1;
        }
        return spec.options
            .where((o) => counts.containsKey(o.value))
            .map((o) =>
                '${o.label} ${formatPercent(counts[o.value]! / values.length, decimals: 0)}')
            .join(' · ');
      case DecisionKind.toggle:
        final yes = values.where((v) => v == true).length;
        return 'Yes ${formatPercent(yes / values.length, decimals: 0)}';
      case DecisionKind.slider:
        final nums = values.whereType<num>().map((n) => n.toDouble()).toList()
          ..sort();
        if (nums.isEmpty) return null;
        final mean = nums.reduce((a, b) => a + b) / nums.length;
        return 'Average ${formatDecision(spec, mean)} '
            '(range ${formatDecision(spec, nums.first)}–${formatDecision(spec, nums.last)})';
    }
  }

  List<String> _spread(MetricDef m, List<double> values) {
    if (values.isEmpty) return [m.label, '—', '—', '—'];
    values.sort();
    final median = values[values.length ~/ 2];
    return [
      m.label,
      formatMetric(m.format, values.first),
      formatMetric(m.format, median),
      formatMetric(m.format, values.last),
    ];
  }

  List<String> _calibration(
      ScenarioEngine engine, List<SimSession> sessions, int round) {
    final errors = <double>[];
    var overconfident = 0, n = 0;
    for (final s in sessions) {
      if (s.rounds.length < round) continue;
      final r = s.rounds[round - 1];
      final p = r.journal.predictedValue;
      final actual = r.result.metrics[engine.predictionMetric];
      if (p == null || actual == null) continue;
      n++;
      final err = (p - actual).abs() / math.max(actual.abs(), 1);
      errors.add(err);
      if (r.journal.confidence >= 4 && err > 0.25) overconfident++;
    }
    if (errors.isEmpty) return ['$round', '—', '—'];
    errors.sort();
    return [
      '$round',
      formatPercent(errors[errors.length ~/ 2], decimals: 0),
      '$overconfident of $n',
    ];
  }

  List<MapEntry<String, int>> _feedbackCounts(List<SimSession> sessions) {
    final counts = <String, int>{};
    for (final s in sessions) {
      final seen = <String>{};
      for (final r in s.rounds) {
        for (final f in r.reasoning) {
          if (seen.add(f.text)) counts[f.text] = (counts[f.text] ?? 0) + 1;
        }
      }
    }
    return counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }

  double _transferMiss(ScenarioEngine e, List<SimSession> completed) =>
      completed
          .where((s) => s.debrief.transferChoice != e.transfer.correctIndex)
          .length /
      completed.length;

  List<String> _topics(ScenarioEngine engine, List<SimSession> sessions,
      List<SimSession> completed) {
    final conceptCounts = <String, int>{};
    for (final s in sessions) {
      for (final r in s.rounds) {
        for (final f in r.reasoning) {
          if (f.conceptId != null) {
            conceptCounts[f.conceptId!] = (conceptCounts[f.conceptId!] ?? 0) + 1;
          }
        }
      }
    }
    final top = conceptCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final out = <String>[
      for (final e in top.take(2))
        if (conceptById(e.key) case final c?)
          '${c.name}: flagged in ${e.value} round(s) of reasoning feedback.',
    ];
    // The round where final outcomes diverged most is a good discussion
    // anchor.
    var bestRound = 0;
    var bestSpread = -1.0;
    final key = engine.predictionMetric;
    for (var r = 1; r <= engine.roundCount; r++) {
      final v = [
        for (final s in sessions)
          if (s.rounds.length >= r) s.rounds[r - 1].result.metrics[key] ?? 0
      ];
      if (v.length < 2) continue;
      final spread = v.reduce(math.max) - v.reduce(math.min);
      if (spread > bestSpread) {
        bestSpread = spread;
        bestRound = r;
      }
    }
    if (bestRound > 0) {
      final title = engine
          .roundBrief(engine.initialState('standard', 1), bestRound, 'standard')
          .title;
      out.add('${engine.roundUnit} $bestRound ("$title") produced the widest '
          'spread of results — compare two contrasting decisions.');
    }
    if (completed.isNotEmpty && _transferMiss(engine, completed) > 0.3) {
      out.add('Revisit the transfer question: many students did not apply '
          'the principle to the new situation.');
    }
    if (out.isEmpty) out.add('Not enough data yet.');
    return out;
  }
}
