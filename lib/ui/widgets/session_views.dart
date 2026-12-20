import 'package:flutter/material.dart';

import '../../content/catalog.dart';
import '../../data/models.dart';
import '../../engine/engine.dart';
import '../../engine/registry.dart';
import '../store_scope.dart';
import 'common.dart';

/// Read-only views of a session shared by the debrief, the summary, the
/// comparison and the faculty review screens.

class DecisionTimeline extends StatelessWidget {
  const DecisionTimeline({super.key, required this.session, this.rounds});
  final SimSession session;

  /// Restrict to these rounds (portfolio selection).
  final List<int>? rounds;

  @override
  Widget build(BuildContext context) {
    final engine = engineFor(session.scenarioId);
    final t = Theme.of(context);
    final headline = engine.metrics.where((m) => m.headline).toList();
    final items = <Widget>[];
    for (final r in session.rounds) {
      if (rounds != null && !rounds!.contains(r.round)) continue;
      final before = r.round == 1
          ? session.initialState
          : session.rounds[r.round - 2].result.state;
      final brief = context.store.briefFor(session, before, r.round);
      final specs = engine.decisionSpecs(before, r.round, session.conditions);
      items.add(Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(radius: 14, child: Text('${r.round}')),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${engine.roundUnit} ${r.round}: ${brief.title}',
                      style: t.textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Text(
                    specs
                        .map((sp) =>
                            '${sp.label}: ${formatDecision(sp, r.decisions[sp.id])}')
                        .join(' · '),
                    style: t.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    headline
                        .map((m) =>
                            '${m.label} ${formatMetric(m.format, r.result.metrics[m.key] ?? 0)}')
                        .join(' · '),
                    style: t.textTheme.bodySmall
                        ?.copyWith(color: t.colorScheme.primary),
                  ),
                  if (r.journal.assumptions.isNotEmpty)
                    Text('Assumed: ${r.journal.assumptions}',
                        style: t.textTheme.bodySmall
                            ?.copyWith(fontStyle: FontStyle.italic)),
                ],
              ),
            ),
          ],
        ),
      ));
    }
    return Column(children: items);
  }
}

class PredictionTable extends StatelessWidget {
  const PredictionTable({super.key, required this.session});
  final SimSession session;

  @override
  Widget build(BuildContext context) {
    final engine = engineFor(session.scenarioId);
    final m = engine.metrics.firstWhere((x) => x.key == engine.predictionMetric);
    return DataTableView([
      [engine.roundUnit, 'Predicted ${m.label.toLowerCase()}', 'Actual', 'Confidence'],
      for (final r in session.rounds)
        [
          '${r.round}',
          r.journal.predictedValue == null
              ? '—'
              : formatMetric(m.format, r.journal.predictedValue!),
          formatMetric(m.format, r.result.metrics[m.key] ?? 0),
          '${r.journal.confidence}/5',
        ],
    ]);
  }
}

/// Concept feedback from every round, grouped by concept.
class ConceptSummary extends StatelessWidget {
  const ConceptSummary({super.key, required this.session});
  final SimSession session;

  @override
  Widget build(BuildContext context) {
    final grouped = <String, List<String>>{};
    for (final r in session.rounds) {
      for (final f in [...r.result.concept, ...r.reasoning]) {
        final key = f.conceptId ?? '_general';
        final list = grouped[key] ??= [];
        final text = '${engineFor(session.scenarioId).roundUnit} ${r.round}: '
            '${f.text}';
        if (!list.contains(text)) list.add(text);
      }
    }
    final t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final e in grouped.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(conceptById(e.key)?.name ?? 'General',
                    style: t.textTheme.titleSmall),
                if (conceptById(e.key) != null)
                  Text(conceptById(e.key)!.summary,
                      style: t.textTheme.bodySmall),
                const SizedBox(height: 4),
                BulletList(e.value.take(4).toList()),
              ],
            ),
          ),
      ],
    );
  }
}

/// Final-round headline results.
Map<String, double> finalMetrics(SimSession s) => s.rounds.isEmpty
    ? engineFor(s.scenarioId).openingMetrics(s.initialState)
    : s.rounds.last.result.metrics;

List<MetricDef> headlineMetrics(String scenarioId) {
  final e = engineFor(scenarioId);
  final keys = {...e.metrics.where((m) => m.headline).map((m) => m.key)};
  return [
    ...e.metrics.where((m) => keys.contains(m.key)),
    ...e.metrics.where((m) => m.key == 'cumulativeProfit'),
  ];
}

/// Plain-text (Markdown) report of a session, clearly labelled as simulated.
String sessionReport(SimSession s,
    {PortfolioArtifact? artifact, RubricReview? review}) {
  final info = scenarioById(s.scenarioId);
  final engine = engineFor(s.scenarioId);
  final b = StringBuffer();
  b.writeln('# ${artifact?.title ?? info.title}');
  b.writeln();
  b.writeln('> SIMULATED LEARNING EXERCISE. This report describes decisions '
      'made in a fictional business simulation with simplified, stated '
      'assumptions. It is not consulting, management or employment '
      'experience.');
  b.writeln();
  b.writeln('- Scenario: ${info.title} (model v${s.scenarioVersion}, '
      '${s.conditions} conditions)');
  b.writeln('- Role: ${info.role}');
  b.writeln('- Student: ${s.studentName}');
  if (s.completedAt != null) {
    b.writeln('- Completed: ${s.completedAt!.toIso8601String().substring(0, 10)}');
  }
  b.writeln();
  b.writeln('## Scenario brief');
  b.writeln(info.context);
  b.writeln();
  for (final o in info.objectives) {
    b.writeln('- $o');
  }
  b.writeln();
  b.writeln('## Plan');
  b.writeln('- Objective: ${s.plan.objective}');
  b.writeln('- Assumptions: ${s.plan.assumptions}');
  b.writeln('- Strategy: ${s.plan.strategy}');
  b.writeln();
  b.writeln('## Selected decisions and outcomes');
  final selected = artifact?.selectedRounds ?? [for (final r in s.rounds) r.round];
  for (final r in s.rounds.where((r) => selected.contains(r.round))) {
    final before =
        r.round == 1 ? s.initialState : s.rounds[r.round - 2].result.state;
    final specs = engine.decisionSpecs(before, r.round, s.conditions);
    b.writeln('### ${engine.roundUnit} ${r.round}: '
        '${engine.roundBrief(before, r.round, s.conditions).title}');
    for (final sp in specs) {
      b.writeln('- ${sp.label}: ${formatDecision(sp, r.decisions[sp.id])}');
    }
    b.writeln('- Reasoning: ${r.journal.objective} Assumed: '
        '${r.journal.assumptions} Rejected: ${r.journal.rejectedAlternative}');
    for (final m in engine.metrics.where((m) => m.headline)) {
      b.writeln('- ${m.label}: ${formatMetric(m.format, r.result.metrics[m.key] ?? 0)}');
    }
    if (r.post != null) {
      b.writeln('- Reflection: ${r.post!.assumptionFailed} Next: '
          '${r.post!.nextAdjustment}');
    }
    b.writeln();
  }
  if (artifact != null && artifact.reasoning.isNotEmpty) {
    b.writeln('## Reasoning and assumptions');
    b.writeln(artifact.reasoning);
    b.writeln();
  }
  b.writeln('## Reflection');
  b.writeln(artifact?.reflection.isNotEmpty == true
      ? artifact!.reflection
      : s.debrief.memo);
  b.writeln();
  final diff = artifact?.doDifferently.isNotEmpty == true
      ? artifact!.doDifferently
      : s.debrief.doDifferently;
  if (diff.isNotEmpty) {
    b.writeln('## What I would do differently');
    b.writeln(diff);
    b.writeln();
  }
  if (review != null && (artifact?.includeFacultyFeedback ?? true)) {
    b.writeln('## Faculty feedback');
    for (final d in rubric) {
      final score = review.scores[d.id];
      if (score != null) {
        b.writeln('- ${d.name}: ${rubricLevels[score]}'
            '${(review.comments[d.id] ?? '').isNotEmpty ? ' — ${review.comments[d.id]}' : ''}');
      }
    }
    if (review.overall.isNotEmpty) b.writeln('\n${review.overall}');
    b.writeln();
  }
  b.writeln('---');
  b.writeln('Generated by MBA Practice Lab. All figures are simulated.');
  return b.toString();
}
