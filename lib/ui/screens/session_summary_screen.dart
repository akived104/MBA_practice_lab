import 'package:flutter/material.dart';

import '../../content/catalog.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../engine/registry.dart';
import '../session_router.dart';
import '../store_scope.dart';
import '../widgets/common.dart';
import '../widgets/session_views.dart';
import 'coach_screen.dart';
import 'compare_screen.dart';
import 'portfolio_screen.dart';
import 'practice_coach_screen.dart';
import 'round_result_screen.dart';

/// Completed session: results, model answers, faculty feedback, and the
/// Improve/Demonstrate actions (replay, compare, save to portfolio).
class SessionSummaryScreen extends StatelessWidget {
  const SessionSummaryScreen({super.key, required this.sessionId});
  final String sessionId;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final s = store.session(sessionId);
    if (s == null) {
      return const Scaffold(body: Center(child: Text('Session not found')));
    }
    final info = scenarioById(s.scenarioId);
    final engine = engineFor(s.scenarioId);
    final t = Theme.of(context);
    final review = store.releasedReview(s.id);
    final transferCorrect =
        s.debrief.transferChoice == engine.transfer.correctIndex;
    final related = store.mySessions
        .where((x) =>
            x.id != s.id &&
            x.scenarioId == s.scenarioId &&
            x.rounds.isNotEmpty &&
            (x.replayOfId == s.id ||
                s.replayOfId == x.id ||
                x.status == SessionStatus.completed))
        .toList();
    final showExplanations = store.automatedFeedbackVisible(s);

    return Scaffold(
      appBar: AppBar(
        title: Text(info.title),
        actions: [
          IconButton(
            tooltip: 'Export report',
            icon: const Icon(Icons.ios_share),
            onPressed: () => showTextExport(context,
                title: 'Simulation report',
                text: sessionReport(s, review: review)),
          ),
        ],
      ),
      body: PageBody(
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Scenario complete',
                    style: t.textTheme.headlineSmall),
              ),
              const SimulatedBadge(),
            ],
          ),
          Text('${conditionLabelFor(s)} · model v${s.scenarioVersion} · '
              'completed ${formatDateTime(s.completedAt ?? s.updatedAt)}'),
          const SizedBox(height: 16),
          SectionCard(
            title: 'What next?',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.replay),
                  label: const Text('Replay: same conditions'),
                  onPressed: s.assignmentId != null
                      ? null
                      : () async {
                          final r = await guarded(context,
                              () => store.startReplay(s, sameConditions: true));
                          if (r != null && context.mounted) {
                            openSession(context, r);
                          }
                        },
                ),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.shuffle),
                  label: const Text('Replay: new conditions'),
                  onPressed: s.assignmentId != null
                      ? null
                      : () async {
                          final r = await guarded(context,
                              () => store.startReplay(s, sameConditions: false));
                          if (r != null && context.mounted) {
                            openSession(context, r);
                          }
                        },
                ),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: const Text('Get a new practice case'),
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => PracticeCoachScreen(
                              initialMessage:
                                  'I just finished ${scenarioById(s.scenarioId).title}. '
                                  'Give me a new practice case based on it.'))),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: const Text('Save to portfolio'),
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              PortfolioEditorScreen(sessionId: s.id))),
                ),
              ],
            ),
          ),
          CoachLauncherCard(sessionId: s.id),
          if (s.assignmentId != null)
            Text('Replays of assigned work are disabled; start a '
                'self-directed attempt from the library to practise.',
                style: t.textTheme.bodySmall),
          if (related.isNotEmpty)
            SectionCard(
              title: 'Compare with another attempt',
              child: Column(
                children: [
                  for (final r in related.take(5))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.compare_arrows),
                      title: Text(
                          '${r.replayOfId == s.id ? 'Replay' : r.id == s.replayOfId ? 'Original attempt' : 'Attempt'} · '
                          '${conditionLabelFor(r)}'),
                      subtitle: Text('${statusLabel(r)} · '
                          '${formatDateTime(r.createdAt)}'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  CompareScreen(aId: r.id, bId: s.id))),
                    ),
                ],
              ),
            ),
          SectionCard(
            title: 'Business outcomes',
            subtitle: 'Results of the simulated business, not a measure of '
                'your ability',
            child: DataTableView([
              ['Indicator', 'Final'],
              for (final m in headlineMetrics(s.scenarioId))
                [m.label, formatMetric(m.format, finalMetrics(s)[m.key] ?? 0)],
            ]),
          ),
          if (review != null)
            SectionCard(
              title: 'Faculty feedback',
              subtitle: 'Reviewed by ${review.reviewer}',
              child: ReviewView(review: review),
            ),
          SectionCard(
            title: 'Transfer question',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(engine.transfer.question, style: t.textTheme.titleSmall),
                const SizedBox(height: 4),
                Text('Your answer: '
                    '${s.debrief.transferChoice == null ? '—' : engine.transfer.options[s.debrief.transferChoice!]}'),
                const SizedBox(height: 4),
                Pill(transferCorrect ? 'Matches the model answer' : 'Differs from the model answer',
                    icon: transferCorrect ? Icons.check : Icons.info_outline),
                const SizedBox(height: 8),
                Text('Model answer: '
                    '${engine.transfer.options[engine.transfer.correctIndex]}'),
                const SizedBox(height: 4),
                Text(engine.transfer.explanation),
              ],
            ),
          ),
          SectionCard(
            title: 'Timeline',
            subtitle: 'Tap a round to see its full results',
            child: Column(
              children: [
                DecisionTimeline(session: s),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final r in s.rounds)
                      ActionChip(
                        label: Text('${engine.roundUnit} ${r.round}'),
                        onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => RoundResultScreen(
                                    sessionId: s.id, round: r.round))),
                      ),
                  ],
                ),
              ],
            ),
          ),
          SectionCard(
            title: 'Predictions against outcomes',
            child: PredictionTable(session: s),
          ),
          if (showExplanations)
            SectionCard(
              title: 'Concept-linked explanations',
              child: ConceptSummary(session: s),
            ),
          SectionCard(
            title: 'Your debrief',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < engine.debriefQuestions.length; i++)
                  InfoRow(engine.debriefQuestions[i],
                      s.debrief.reflections[i] ?? '—'),
                const Divider(),
                Text('Management memo', style: t.textTheme.titleSmall),
                const SizedBox(height: 4),
                SelectableText(s.debrief.memo),
                const Divider(),
                InfoRow('Transfer explanation', s.debrief.transferAnswer),
                InfoRow('What I would do differently', s.debrief.doDifferently),
              ],
            ),
          ),
          ExpansionTile(
            title: const Text('Session record'),
            subtitle: Text('Model v${s.scenarioVersion} · seed ${s.seed}'),
            children: [
              for (final e in s.events)
                ListTile(
                  dense: true,
                  title: Text(e.type.replaceAll('_', ' ')),
                  subtitle: Text('${formatDateTime(e.at)}  ${e.detail}'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

String conditionLabelFor(SimSession s) =>
    s.conditions == 'alternative' ? 'Alternative conditions' : 'Standard conditions';

class ReviewView extends StatelessWidget {
  const ReviewView({super.key, required this.review});
  final RubricReview review;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final d in rubric)
          if (review.scores[d.id] != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${d.name} · ${rubricLevels[review.scores[d.id]]}',
                      style: t.textTheme.titleSmall),
                  if ((review.comments[d.id] ?? '').isNotEmpty)
                    Text(review.comments[d.id]!),
                ],
              ),
            ),
        if (review.transferComment.isNotEmpty) ...[
          const Divider(),
          Text('On your transfer answer', style: t.textTheme.titleSmall),
          Text(review.transferComment),
        ],
        if (review.overall.isNotEmpty) ...[
          const Divider(),
          Text(review.overall),
        ],
      ],
    );
  }
}
