import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/app_store.dart';
import '../../data/models.dart';
import '../../engine/registry.dart';
import '../session_router.dart';
import '../store_scope.dart';
import '../widgets/common.dart';
import '../widgets/session_views.dart';
import '../widgets/trend_chart.dart';
import 'coach_screen.dart';

/// End-of-scenario debrief (Module F): timeline, predictions vs outcomes,
/// concept-linked explanations, reflection, memo and a transfer question.
class DebriefScreen extends StatefulWidget {
  const DebriefScreen({super.key, required this.sessionId});
  final String sessionId;

  @override
  State<DebriefScreen> createState() => _DebriefScreenState();
}

class _DebriefScreenState extends State<DebriefScreen> {
  Debrief? _d;
  Timer? _timer;
  AppStore? _store;

  @override
  void dispose() {
    _timer?.cancel();
    _save();
    super.dispose();
  }

  void _update(Debrief d) {
    setState(() => _d = d);
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 600), _save);
  }

  void _save() {
    final d = _d;
    if (d != null) _store?.saveDebrief(widget.sessionId, d);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    _store = store;
    final s = store.session(widget.sessionId);
    if (s == null) {
      return const Scaffold(body: Center(child: Text('Session not found')));
    }
    final d = _d ??= s.debrief;
    final engine = engineFor(s.scenarioId);
    final t = Theme.of(context);
    final showExplanations = store.automatedFeedbackVisible(s);
    final prefs = store.profile?.accessibility ?? const AccessibilityPrefs();
    final opening = engine.openingMetrics(s.initialState);
    final memoWords = d.memo.trim().isEmpty
        ? 0
        : d.memo.trim().split(RegExp(r'\s+')).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Debrief')),
      body: PageBody(
        children: [
          Text('Look back before you look ahead.',
              style: t.textTheme.titleLarge),
          const SizedBox(height: 4),
          const Text('Your work is saved as you type. Simulated results '
              'describe the fictional business, not your ability.'),
          const SizedBox(height: 16),
          CoachLauncherCard(sessionId: s.id, interview: false),
          SectionCard(
            title: 'Timeline of decisions and results',
            child: DecisionTimeline(session: s),
          ),
          SectionCard(
            title: 'Predictions against outcomes',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PredictionTable(session: s),
                const SizedBox(height: 12),
                TrendChart(
                  title: engine.metrics
                      .firstWhere((m) => m.key == engine.predictionMetric)
                      .label,
                  format: engine.metrics
                      .firstWhere((m) => m.key == engine.predictionMetric)
                      .format,
                  preferTable: prefs.preferTables,
                  points: [
                    for (final r in s.rounds)
                      ('${engine.roundUnit[0]}${r.round}',
                          r.result.metrics[engine.predictionMetric] ?? 0),
                  ],
                  comparison: [
                    for (final r in s.rounds)
                      ('${engine.roundUnit[0]}${r.round}',
                          r.journal.predictedValue ?? 0),
                  ],
                  comparisonLabel: 'Your prediction',
                ),
              ],
            ),
          ),
          SectionCard(
            title: 'Where you started and finished',
            child: DataTableView([
              ['Indicator', 'Start', 'End'],
              for (final m in headlineMetrics(s.scenarioId))
                [
                  m.label,
                  formatMetric(m.format, opening[m.key] ?? 0),
                  formatMetric(m.format, finalMetrics(s)[m.key] ?? 0),
                ],
            ]),
          ),
          if (showExplanations)
            SectionCard(
              title: 'Concept-linked explanations',
              subtitle: 'Automated, rule-based, built from your session data',
              child: ConceptSummary(session: s),
            ),
          SectionCard(
            title: 'Reflection questions',
            child: Column(
              children: [
                for (var i = 0; i < engine.debriefQuestions.length; i++)
                  JournalField(
                    label: engine.debriefQuestions[i],
                    initial: d.reflections[i] ?? '',
                    minLines: 2,
                    maxLines: 5,
                    maxLength: 800,
                    onChanged: (v) => _update(
                        d.copyWith(reflections: {...d.reflections, i: v})),
                  ),
              ],
            ),
          ),
          SectionCard(
            title: 'Management memo',
            subtitle: engine.memoPrompt,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                JournalField(
                  label: 'Your recommendation',
                  initial: d.memo,
                  minLines: 8,
                  maxLines: 20,
                  showWordCount: true,
                  onChanged: (v) => _update(d.copyWith(memo: v)),
                ),
                LinearProgressIndicator(
                    value: (memoWords / 300).clamp(0, 1).toDouble()),
                const SizedBox(height: 4),
                Text('$memoWords / ~300 words', style: t.textTheme.bodySmall),
              ],
            ),
          ),
          SectionCard(
            title: 'A new situation',
            subtitle: 'Apply the same principle in a different business',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(engine.transfer.situation),
                const SizedBox(height: 8),
                Text(engine.transfer.question, style: t.textTheme.titleSmall),
                RadioGroup<int>(
                  groupValue: d.transferChoice,
                  onChanged: (v) {
                    if (v != null) _update(d.copyWith(transferChoice: v));
                  },
                  child: Column(
                    children: [
                      for (var i = 0; i < engine.transfer.options.length; i++)
                        RadioListTile<int>(
                          contentPadding: EdgeInsets.zero,
                          value: i,
                          title: Text(engine.transfer.options[i]),
                        ),
                    ],
                  ),
                ),
                JournalField(
                  label: engine.transfer.prompt,
                  initial: d.transferAnswer,
                  minLines: 3,
                  maxLines: 8,
                  maxLength: 1200,
                  onChanged: (v) => _update(d.copyWith(transferAnswer: v)),
                ),
                Text('The model answer appears after you complete the '
                    'debrief.',
                    style: t.textTheme.bodySmall),
              ],
            ),
          ),
          SectionCard(
            title: 'What I would do differently',
            child: JournalField(
              label: 'One or two sentences',
              initial: d.doDifferently,
              maxLength: 400,
              onChanged: (v) => _update(d.copyWith(doDifferently: v)),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              icon: const Icon(Icons.task_alt),
              label: const Text('Complete scenario'),
              onPressed: () async {
                _timer?.cancel();
                await store.saveDebrief(s.id, d);
                if (!context.mounted) return;
                final missing = store.debriefMissing(store.session(s.id)!);
                if (missing.isNotEmpty) {
                  showMessage(context, 'Please add ${missing.join(', ')}.',
                      error: true);
                  return;
                }
                final ok = await confirm(context,
                    title: 'Complete this scenario?',
                    message: 'Your debrief will be submitted and can no '
                        'longer be edited.',
                    confirmLabel: 'Complete');
                if (!ok || !context.mounted) return;
                final done = await guarded(context, () async {
                  await store.completeSession(s.id);
                  return true;
                });
                if (done == true && context.mounted) {
                  openSession(context, store.session(s.id)!, replace: true);
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}
