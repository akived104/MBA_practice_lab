import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../data/coach.dart';
import '../../data/progress.dart';
import '../store_scope.dart';
import '../transcript_pdf.dart';
import '../widgets/skill_radar.dart';
import '../widgets/common.dart';
import 'concept_screen.dart';
import 'leaderboard_screen.dart';
import 'portfolio_screen.dart';

/// Progress scorecard: the learner's index, subjects, calibration,
/// milestones and concepts, plus a downloadable transcript as proof.
class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key});

  Future<void> _download(BuildContext context, ProgressReport r) async {
    await guarded(context, () async {
      final bytes = await buildTranscriptPdf(r);
      final stamp = r.generatedAt.toIso8601String().substring(0, 10);
      await Printing.sharePdf(
          bytes: bytes, filename: 'practice-transcript-$stamp.pdf');
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final r = ProgressReport.of(store);
    final t = Theme.of(context);
    final portfolioCount = store.portfolio.length;
    final boardrooms = [
      for (final th in store.myCoachThreads)
        if (th.mode == CoachMode.boardroom &&
            th.feedback?.decisionQuality != null)
          th.feedback!.decisionQuality!
    ];
    final drills = store.practiceCoach.drills;
    return Scaffold(
      appBar: AppBar(title: const Text('Progress')),
      body: PageBody(
        children: [
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 84,
                      height: 84,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox.expand(
                            child: CircularProgressIndicator(
                              value: r.index / 100,
                              strokeWidth: 8,
                              backgroundColor:
                                  t.colorScheme.surfaceContainerHighest,
                            ),
                          ),
                          Semantics(
                            label: 'Progress index ${r.index} out of 100',
                            excludeSemantics: true,
                            child: Text('${r.index}',
                                style: t.textTheme.headlineMedium),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Progress index · ${r.level}',
                              style: t.textTheme.titleMedium),
                          const SizedBox(height: 4),
                          Text(
                              'Measures practice and reflection — not '
                              'ability, and never a grade.',
                              style: t.textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                for (final e in r.components.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Expanded(child: Text(e.key)),
                          Text('${(e.value * 100).round()}% · weight '
                              '${(ProgressReport.weights[e.key]! * 100).round()}%',
                              style: t.textTheme.bodySmall),
                        ]),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(
                            value: e.value,
                            minHeight: 6,
                            borderRadius: BorderRadius.circular(3)),
                      ],
                    ),
                  ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: const Text('Download practice transcript'),
                      onPressed: () => _download(context, r),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.verified_outlined),
                      label: const Text('Verify a transcript'),
                      onPressed: () => _verify(context),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SelectableText('Verification code: ${r.verificationCode}',
                    style: t.textTheme.bodySmall
                        ?.copyWith(fontFamily: 'monospace')),
              ],
            ),
          ),
          SectionCard(
            title: 'At a glance',
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _Stat('Simulations completed',
                    '${r.scenariosCompleted} / ${r.scenariosAvailable}'),
                _Stat('Subjects practised',
                    '${r.subjectsPractised} / ${r.subjectsAvailable}'),
                _Stat('Rounds locked', '${r.roundsLocked}'),
                _Stat('Reflections written', '${r.reflections}'),
                _Stat(
                    'Transfer correct',
                    r.transferAnswered == 0
                        ? '—'
                        : '${r.transferCorrect} / ${r.transferAnswered}'),
                _Stat('Insights read', '${r.insightsRead}'),
                _Stat('Mock interviews', '${r.mockInterviews}'),
                _Stat('Boardroom Challenges', '${boardrooms.length}'),
                _Stat(
                    'Best decision quality',
                    boardrooms.isEmpty
                        ? '—'
                        : '${boardrooms.reduce((a, b) => a > b ? a : b)} / 100'),
                _Stat('Coach drills', drills.isEmpty
                    ? '0'
                    : '${drills.length} · avg ${(drills.map((d) => d.score).reduce((a, b) => a + b) / drills.length).toStringAsFixed(1)}/5'),
              ],
            ),
          ),
          SectionCard(
            title: 'Skill radar',
            subtitle: 'Your practice across subjects',
            child: SkillRadar(scores: subjectSkillScores(r)),
          ),
          SectionCard(
            title: 'Subjects',
            child: Column(
              children: [
                for (final s in r.subjects)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        SizedBox(
                            width: 180,
                            child: Text(s.subject.name,
                                overflow: TextOverflow.ellipsis)),
                        Expanded(
                          child: LinearProgressIndicator(
                              value: s.available == 0
                                  ? 0
                                  : s.completed / s.available,
                              minHeight: 8,
                              borderRadius: BorderRadius.circular(4)),
                        ),
                        const SizedBox(width: 8),
                        Text('${s.completed}/${s.available}'),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          SectionCard(
            title: 'Forecast calibration',
            subtitle: 'How close your journal predictions were to the '
                'results',
            child: Text(r.calibrationOverall == null
                ? 'Lock a round with a prediction to start tracking this.'
                : r.calibrationEarly == null
                    ? 'Average accuracy ${(r.calibrationOverall! * 100).round()}% '
                        'so far. After a few more rounds you will see whether '
                        'it is improving.'
                    : 'Early predictions: ${(r.calibrationEarly! * 100).round()}% '
                        'accurate. Recent: '
                        '${(r.calibrationRecent! * 100).round()}%. '
                        '${r.calibrationRecent! > r.calibrationEarly! + 0.02 ? 'Your forecasting is improving.' : r.calibrationRecent! < r.calibrationEarly! - 0.02 ? 'Recent forecasts were less accurate — check which assumptions failed.' : 'Your accuracy is steady.'}'),
          ),
          SectionCard(
            title: 'Milestones',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in r.milestones)
                  Tooltip(
                    message: m.description,
                    child: Chip(
                      avatar: Icon(
                          m.achieved
                              ? Icons.emoji_events
                              : Icons.lock_outline,
                          size: 18,
                          color: m.achieved ? Colors.amber.shade800 : null),
                      label: Text(m.title),
                      backgroundColor: m.achieved
                          ? t.colorScheme.secondaryContainer
                          : null,
                    ),
                  ),
              ],
            ),
          ),
          SectionCard(
            title: 'Concepts',
            subtitle: 'From your own attempts, diagnostics and feedback',
            child: Column(
              children: [
                for (final c in r.concepts)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(switch (c.status) {
                      MasteryStatus.secure => Icons.check_circle,
                      MasteryStatus.needsWork => Icons.flag_outlined,
                      MasteryStatus.practised => Icons.timelapse,
                      MasteryStatus.notStarted => Icons.radio_button_unchecked,
                    },
                        color: switch (c.status) {
                          MasteryStatus.secure => Colors.green.shade700,
                          MasteryStatus.needsWork => t.colorScheme.error,
                          _ => null,
                        }),
                    title: Text(c.concept.name),
                    trailing: Text(masteryLabel(c.status),
                        style: t.textTheme.bodySmall),
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) =>
                                ConceptScreen(conceptId: c.concept.id))),
                  ),
              ],
            ),
          ),
          if (r.rubricAverages.isNotEmpty)
            SectionCard(
              title: 'Faculty feedback',
              subtitle: 'Average rubric level from released reviews (1–4)',
              child: Column(
                children: [
                  for (final e in r.rubricAverages.entries)
                    InfoRow(e.key, e.value.toStringAsFixed(1)),
                ],
              ),
            ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.leaderboard_outlined),
              title: const Text('Leaderboard'),
              subtitle: const Text('Compare finished attempts on this device'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const LeaderboardScreen())),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.folder_open_outlined),
              title: const Text('Portfolio'),
              subtitle: Text(portfolioCount == 0
                  ? 'Save completed simulations with your reasoning'
                  : '$portfolioCount saved item(s)'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const PortfolioScreen())),
            ),
          ),
          SectionCard(
            title: 'Backup',
            subtitle: 'Move your progress to another device or browser',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.upload_outlined),
                  label: const Text('Create backup'),
                  onPressed: () => showTextExport(context,
                      title: 'Your backup — copy and keep it safe',
                      text: store.exportMyData()),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.download_outlined),
                  label: const Text('Restore from backup'),
                  onPressed: () => _restore(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _restore(BuildContext context) async {
    final c = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore from backup'),
        content: SizedBox(
          width: 560,
          child: TextField(
            controller: c,
            maxLines: 10,
            decoration: const InputDecoration(
                hintText: 'Paste the backup text here'),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text),
              child: const Text('Restore')),
        ],
      ),
    );
    c.dispose();
    if (raw == null || raw.trim().isEmpty || !context.mounted) return;
    final store = context.storeRead;
    final n = await guarded(context, () => store.restoreBackup(raw));
    if (n != null && context.mounted) {
      showMessage(context, 'Restored $n attempt(s).');
    }
  }

  Future<void> _verify(BuildContext context) async {
    final c = TextEditingController();
    final code = TextEditingController();
    String? result;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Verify a transcript'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Paste the learner\'s backup and the code '
                      'printed on their transcript. The app recomputes the '
                      'code from the completed attempts in the backup.'),
                  const SizedBox(height: 12),
                  TextField(
                    controller: code,
                    decoration: const InputDecoration(
                        labelText: 'Code on the transcript'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: c,
                    maxLines: 6,
                    decoration:
                        const InputDecoration(labelText: 'Backup text'),
                  ),
                  if (result != null) ...[
                    const SizedBox(height: 12),
                    Text(result!),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close')),
            FilledButton(
              onPressed: () {
                final v = ProgressReport.verifyBackup(c.text);
                setState(() {
                  if (v == null) {
                    result = 'That is not a valid MBA Practice Lab backup.';
                  } else if (v.$1 == code.text.trim().toUpperCase()) {
                    result = '✓ Match. The backup for ${v.$3} contains '
                        '${v.$2} completed attempt(s) and produces this code.';
                  } else {
                    result = '✗ No match. The backup produces ${v.$1}.';
                  }
                });
              },
              child: const Text('Verify'),
            ),
          ],
        ),
      ),
    );
    c.dispose();
    code.dispose();
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Container(
      width: 160,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: t.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: t.textTheme.labelMedium
                  ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 4),
          Text(value, style: t.textTheme.titleLarge),
        ],
      ),
    );
  }
}
