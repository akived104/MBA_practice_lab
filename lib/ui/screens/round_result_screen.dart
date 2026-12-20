import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../../data/practice_case.dart';
import '../../engine/engine.dart';
import '../../engine/registry.dart';
import '../session_router.dart';
import '../store_scope.dart';
import '../widgets/common.dart';
import '../widgets/round_advisor_card.dart';
import 'workspace_screen.dart' show InboxCard, MetricTile, confidenceLabel;

/// Consequences of a locked round, the three feedback layers, and the
/// post-round reflection (Modules D, E, F).
class RoundResultScreen extends StatefulWidget {
  const RoundResultScreen(
      {super.key, required this.sessionId, required this.round});
  final String sessionId;
  final int round;

  @override
  State<RoundResultScreen> createState() => _RoundResultScreenState();
}

class _RoundResultScreenState extends State<RoundResultScreen> {
  String _failed = '';
  String _next = '';
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final s = store.session(widget.sessionId);
    if (s == null) {
      return const Scaffold(body: Center(child: Text('Session not found')));
    }
    final engine = engineFor(s.scenarioId);
    final rec = s.rounds.firstWhere((r) => r.round == widget.round);
    final before = widget.round == 1
        ? s.initialState
        : s.rounds[widget.round - 2].result.state;
    final previousMetrics = widget.round == 1
        ? engine.openingMetrics(s.initialState)
        : s.rounds[widget.round - 2].result.metrics;
    final brief = store.briefFor(s, before, widget.round);
    final m = rec.result.metrics;
    final predMetric =
        engine.metrics.firstWhere((x) => x.key == engine.predictionMetric);
    final actual = m[engine.predictionMetric]!;
    final predicted = rec.journal.predictedValue;
    final showExplanations = store.automatedFeedbackVisible(s);
    final editable = rec.post == null;
    final isLast = widget.round == engine.roundCount;
    final t = Theme.of(context);

    Future<void> challenge(String text) async {
      final note = await _askChallenge(context, text);
      if (note != null && note.trim().isNotEmpty && context.mounted) {
        await context.storeRead
            .challengeFeedback(s.id, widget.round, text, note.trim());
        if (context.mounted) {
          showMessage(context,
              'Recorded. Your instructor can see your challenge in the review.');
        }
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('${engine.roundUnit} ${widget.round} results'),
        automaticallyImplyLeading: !editable,
      ),
      body: PageBody(
        children: [
          Row(children: [
            Expanded(child: Text(brief.title, style: t.textTheme.titleLarge)),
            const SimulatedBadge(),
          ]),
          if (rec.lateSubmission)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Pill('Submitted after the round deadline',
                  icon: Icons.timer_off_outlined),
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final def in engine.metrics.where((x) => x.headline))
                MetricTile(
                    def: def,
                    value: m[def.key] ?? 0,
                    previous: previousMetrics[def.key]),
            ],
          ),
          const SizedBox(height: 16),
          SectionCard(
            title: 'Expected versus actual',
            child: Column(
              children: [
                InfoRow('You predicted',
                    predicted == null ? '—' : formatMetric(predMetric.format, predicted)),
                InfoRow('Actual ${predMetric.label.toLowerCase()}',
                    formatMetric(predMetric.format, actual)),
                if (predicted != null)
                  InfoRow('Difference',
                      formatMetric(predMetric.format, actual - predicted)),
                InfoRow('Your confidence', confidenceLabel(rec.journal.confidence)),
                InfoRow('You expected', rec.journal.expectation),
              ],
            ),
          ),
          if (DecisionQualityCard.applies(m))
            DecisionQualityCard(metrics: m),
          if (rec.result.messages.isNotEmpty)
            InboxCard(
                messages: [
                  for (final m in rec.result.messages)
                    caseMessage(store.practiceCase(s.caseId), s.scenarioId, m)
                ], title: 'New messages'),
          SectionCard(
            title: 'What changed',
            subtitle: 'Outcome feedback',
            child: Column(
              children: [
                for (final f in rec.result.outcome)
                  FeedbackTile(text: f.text, icon: Icons.insights),
              ],
            ),
          ),
          if (rec.result.ledger.isNotEmpty)
            SectionCard(
              title: engine.ledgerTitle,
              child: _Ledger(lines: rec.result.ledger, format: engine.ledgerFormat),
            ),
          if (showExplanations) ...[
            SectionCard(
              title: 'Why it happened',
              subtitle: 'Concept feedback · automated, rule-based',
              child: Column(
                children: [
                  for (final f in rec.result.concept)
                    FeedbackTile(
                      text: f.text,
                      icon: Icons.lightbulb_outline,
                      onChallenge: () => challenge(f.text),
                    ),
                ],
              ),
            ),
            SectionCard(
              title: 'Your reasoning',
              subtitle: 'Reasoning feedback · automated, compares your '
                  'journal with the result',
              child: rec.reasoning.isEmpty
                  ? const Text('Your forecast was close to the result. Note '
                      'which evidence made it reliable.')
                  : Column(
                      children: [
                        for (final f in rec.reasoning)
                          FeedbackTile(
                            text: f.text,
                            icon: Icons.psychology_outlined,
                            onChallenge: () => challenge(f.text),
                          ),
                      ],
                    ),
            ),
            SectionCard(
              title: 'What this ${engine.roundUnit.toLowerCase()} tested',
              child: Text(brief.tests),
            ),
            RoundAdvisorCard(
              session: s,
              round: widget.round,
              engine: engine,
              previous: previousMetrics,
              brief: brief.tests,
            ),
          ] else
            const SectionCard(
              title: 'Explanations',
              child: Text('Your instructor will release concept and '
                  'reasoning explanations after the debrief. Your results '
                  'above are final.'),
            ),
          SectionCard(
            title: 'Reflect before moving on',
            child: editable
                ? Column(
                    children: [
                      JournalField(
                        label: 'Which assumption failed — or held — and why?',
                        initial: _failed,
                        maxLength: 300,
                        onChanged: (v) => setState(() => _failed = v),
                      ),
                      JournalField(
                        label: isLast
                            ? 'What would you adjust next quarter?'
                            : 'What will you adjust next '
                                '${engine.roundUnit.toLowerCase()}?',
                        initial: _next,
                        maxLength: 300,
                        onChanged: (v) => setState(() => _next = v),
                      ),
                    ],
                  )
                : Column(children: [
                    InfoRow('Assumption', rec.post!.assumptionFailed),
                    InfoRow('Adjustment', rec.post!.nextAdjustment),
                  ]),
          ),
          if (editable)
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                icon: Icon(isLast ? Icons.flag : Icons.arrow_forward),
                label: Text(isLast
                    ? 'Go to the debrief'
                    : 'Continue to ${engine.roundUnit.toLowerCase()} '
                        '${widget.round + 1}'),
                onPressed: _saving ||
                        _failed.trim().isEmpty ||
                        _next.trim().isEmpty
                    ? null
                    : () async {
                        setState(() => _saving = true);
                        final ok = await guarded(context, () async {
                          await context.storeRead.savePostReflection(
                              s.id,
                              widget.round,
                              PostReflection(
                                  assumptionFailed: _failed.trim(),
                                  nextAdjustment: _next.trim()));
                          return true;
                        });
                        if (!context.mounted) return;
                        setState(() => _saving = false);
                        if (ok == true) {
                          openSession(context, context.storeRead.session(s.id)!,
                              replace: true);
                        }
                      },
              ),
            ),
        ],
      ),
    );
  }
}

class _Ledger extends StatelessWidget {
  const _Ledger({required this.lines, this.format = MetricFormat.lakh});
  final List<LedgerLine> lines;
  final MetricFormat format;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(
      children: [
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Expanded(
                  child: Text(l.label,
                      style: l.isTotal
                          ? t.textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w700)
                          : null),
                ),
                Text(formatMetric(format, l.amount),
                    style: l.isTotal
                        ? t.textTheme.bodyMedium
                            ?.copyWith(fontWeight: FontWeight.w700)
                        : null),
              ],
            ),
          ),
      ],
    );
  }
}

Future<String?> _askChallenge(BuildContext context, String feedback) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Challenge this feedback'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('"$feedback"', style: const TextStyle(fontStyle: FontStyle.italic)),
          const SizedBox(height: 12),
          TextField(
            controller: c,
            maxLines: 3,
            autofocus: true,
            decoration: const InputDecoration(
                labelText: 'Why do you think it is wrong or unhelpful?'),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text),
            child: const Text('Submit')),
      ],
    ),
  );
}
