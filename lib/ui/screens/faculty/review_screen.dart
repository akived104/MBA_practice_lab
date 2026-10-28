import 'package:flutter/material.dart';

import '../../../content/catalog.dart';
import '../../../core/format.dart';
import '../../../data/models.dart';
import '../../../engine/registry.dart';
import '../../store_scope.dart';
import '../../widgets/common.dart';
import '../../widgets/session_views.dart';
import '../workspace_screen.dart' show confidenceLabel;

/// Attempts awaiting or having faculty review.
class ReviewQueue extends StatefulWidget {
  const ReviewQueue({super.key});

  @override
  State<ReviewQueue> createState() => _ReviewQueueState();
}

class _ReviewQueueState extends State<ReviewQueue> {
  bool _pendingOnly = true;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final done = store.sessions
        .where((s) => s.status == SessionStatus.completed)
        .where((s) => !_pendingOnly || !(store.reviews[s.id]?.released ?? false))
        .toList();
    return PageBody(
      children: [
        Row(children: [
          const Expanded(
            child: Text('Review journals, memos and transfer answers. '
                'Assessment focuses on learning evidence, not simulated '
                'profit.'),
          ),
          FilterChip(
            label: const Text('Unreleased only'),
            selected: _pendingOnly,
            onSelected: (v) => setState(() => _pendingOnly = v),
          ),
        ]),
        const SizedBox(height: 12),
        if (done.isEmpty)
          const EmptyState(
              icon: Icons.rate_review_outlined,
              title: 'Nothing to review',
              message: 'Completed attempts appear here.'),
        for (final s in done)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: Icon(store.reviews[s.id]?.released == true
                  ? Icons.check_circle
                  : store.reviews[s.id] != null
                      ? Icons.edit_note
                      : Icons.pending_outlined),
              title: Text('${s.studentName} · ${scenarioById(s.scenarioId).title}'),
              subtitle: Text([
                if (s.demo) 'Demo',
                if (s.assignmentId != null)
                  store.assignment(s.assignmentId)?.title ?? 'Assignment',
                'completed ${formatDateTime(s.completedAt ?? s.updatedAt)}',
                if (s.challenges.isNotEmpty)
                  '${s.challenges.length} feedback challenge(s)',
                store.reviews[s.id]?.released == true
                    ? 'feedback released'
                    : store.reviews[s.id] != null
                        ? 'draft review'
                        : 'not reviewed',
              ].join(' · ')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => ReviewScreen(sessionId: s.id))),
            ),
          ),
      ],
    );
  }
}

class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key, required this.sessionId});
  final String sessionId;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  RubricReview? _r;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final s = store.session(widget.sessionId)!;
    final engine = engineFor(s.scenarioId);
    final info = scenarioById(s.scenarioId);
    final existing = store.reviews[s.id];
    final r = _r ??= existing != null
        ? RubricReview.fromJson(existing.toJson())
        : RubricReview(
            id: newId('rev'),
            sessionId: s.id,
            reviewer: store.profile?.name ?? 'Faculty',
            updatedAt: DateTime.now());
    final t = Theme.of(context);
    final scored = rubric.where((d) => r.scores[d.id] != null).toList();
    final weighted = scored.isEmpty
        ? null
        : scored.fold<double>(0, (a, d) => a + d.weight * r.scores[d.id]!) /
            scored.fold<double>(0, (a, d) => a + d.weight);

    return Scaffold(
      appBar: AppBar(title: Text('Review · ${s.studentName}')),
      body: PageBody(
        children: [
          Text(info.title, style: t.textTheme.titleLarge),
          Text('Model v${s.scenarioVersion} · ${s.conditions} conditions · '
              'seed ${s.seed}${s.demo ? ' · demo data' : ''}'),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Plan',
            child: Column(children: [
              InfoRow('Objective', s.plan.objective),
              InfoRow('Assumptions', s.plan.assumptions),
              InfoRow('Strategy', s.plan.strategy),
            ]),
          ),
          SectionCard(
            title: 'Decisions, reasoning and results by round',
            child: Column(
              children: [
                for (final rec in s.rounds)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text('${engine.roundUnit} ${rec.round}'),
                    subtitle: Text(engine.metrics
                        .where((m) => m.headline)
                        .take(3)
                        .map((m) =>
                            '${m.label} ${formatMetric(m.format, rec.result.metrics[m.key] ?? 0)}')
                        .join(' · ')),
                    childrenPadding: const EdgeInsets.only(bottom: 12),
                    children: [
                      DecisionTimeline(session: s, rounds: [rec.round]),
                      InfoRow('Objective', rec.journal.objective),
                      InfoRow('Information used',
                          [...rec.journal.informationUsed, rec.journal.informationNote]
                              .where((x) => x.isNotEmpty)
                              .join(', ')),
                      InfoRow('Assumptions', rec.journal.assumptions),
                      InfoRow('Rejected alternative',
                          rec.journal.rejectedAlternative),
                      InfoRow('Expected', rec.journal.expectation),
                      InfoRow('Confidence', confidenceLabel(rec.journal.confidence)),
                      if (rec.post != null) ...[
                        InfoRow('Assumption review', rec.post!.assumptionFailed),
                        InfoRow('Next adjustment', rec.post!.nextAdjustment),
                      ],
                      if (rec.reasoning.isNotEmpty)
                        InfoRow('Automated reasoning feedback',
                            rec.reasoning.map((f) => f.text).join('\n')),
                    ],
                  ),
              ],
            ),
          ),
          SectionCard(
            title: 'Predictions against outcomes',
            child: PredictionTable(session: s),
          ),
          if (s.challenges.isNotEmpty)
            SectionCard(
              title: 'Feedback the student challenged',
              child: Column(
                children: [
                  for (final c in s.challenges)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.flag_outlined),
                      title: Text('Round ${c.round}: "${c.feedback}"'),
                      subtitle: Text(c.note),
                    ),
                ],
              ),
            ),
          SectionCard(
            title: 'Debrief',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < engine.debriefQuestions.length; i++)
                  InfoRow(engine.debriefQuestions[i],
                      s.debrief.reflections[i] ?? '—'),
                const Divider(),
                Text('Memo (${wordCount(s.debrief.memo)} words)',
                    style: t.textTheme.titleSmall),
                SelectableText(s.debrief.memo),
                const Divider(),
                InfoRow(
                    'Transfer choice',
                    s.debrief.transferChoice == null
                        ? '—'
                        : '${engine.transfer.options[s.debrief.transferChoice!]}'
                            '${s.debrief.transferChoice == engine.transfer.correctIndex ? ' (model answer)' : ''}'),
                InfoRow('Transfer explanation', s.debrief.transferAnswer),
                InfoRow('Would do differently', s.debrief.doDifferently),
              ],
            ),
          ),
          SectionCard(
            title: 'Decision-quality rubric',
            subtitle: 'Weights are a starting design choice for faculty '
                'review. Automated feedback never sets a grade.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final d in rubric) ...[
                  Text('${d.name} (${(d.weight * 100).round()}%)',
                      style: t.textTheme.titleSmall),
                  Text(d.descriptor, style: t.textTheme.bodySmall),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final level in rubricLevels.entries)
                        ChoiceChip(
                          label: Text(level.value),
                          selected: r.scores[d.id] == level.key,
                          onSelected: (_) =>
                              setState(() => r.scores[d.id] = level.key),
                        ),
                    ],
                  ),
                  JournalField(
                    label: 'Comment (optional)',
                    initial: r.comments[d.id] ?? '',
                    onChanged: (v) => r.comments[d.id] = v,
                  ),
                ],
                if (weighted != null)
                  Text('Weighted level: ${weighted.toStringAsFixed(2)} / 4'
                      '${scored.length < rubric.length ? ' (partial)' : ''}',
                      style: t.textTheme.titleSmall),
                const SizedBox(height: 12),
                JournalField(
                  label: 'Comment on the transfer answer',
                  initial: r.transferComment,
                  minLines: 2,
                  maxLines: 4,
                  onChanged: (v) => r.transferComment = v,
                ),
                JournalField(
                  label: 'Overall feedback',
                  initial: r.overall,
                  minLines: 3,
                  maxLines: 8,
                  onChanged: (v) => r.overall = v,
                ),
              ],
            ),
          ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: [
              OutlinedButton(
                onPressed: () async {
                  r.released = false;
                  await store.saveReview(r);
                  if (context.mounted) showMessage(context, 'Draft saved');
                },
                child: const Text('Save draft'),
              ),
              FilledButton(
                onPressed: scored.length < rubric.length
                    ? null
                    : () async {
                        final ok = await confirm(context,
                            title: 'Release feedback?',
                            message: 'The student will see your rubric '
                                'levels and comments.',
                            confirmLabel: 'Release');
                        if (!ok) return;
                        r.released = true;
                        await store.saveReview(r);
                        if (context.mounted) Navigator.pop(context);
                      },
                child: Text(existing?.released == true
                    ? 'Update released feedback'
                    : 'Release to student'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
