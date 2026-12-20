import 'package:flutter/material.dart';

import '../../data/coach.dart';
import '../../data/models.dart';
import '../../data/round_advisor.dart';
import '../../engine/engine.dart';
import '../coach_case.dart';
import '../store_scope.dart';
import 'common.dart';

/// Decision-quality breakdown for engines that score every round
/// (BizSim weights: financial 30, market 20, operations 20, strategy 20,
/// risk 10).
class DecisionQualityCard extends StatelessWidget {
  const DecisionQualityCard({super.key, required this.metrics});
  final Map<String, double> metrics;

  static const dims = {
    'dqFinancial': 'Financial performance',
    'dqMarket': 'Market performance',
    'dqOperations': 'Operational efficiency',
    'dqStrategy': 'Strategic decision-making',
    'dqRisk': 'Risk management',
  };

  static bool applies(Map<String, double> m) =>
      m.containsKey('decisionQuality') && m.containsKey('dqFinancial');

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final total = metrics['decisionQuality'] ?? 0;
    return SectionCard(
      title: 'Decision quality: ${total.round()}/100',
      subtitle: 'Scored by the simulation engine every round, using the '
          'weights in brackets',
      child: Column(
        children: [
          for (final e in dims.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                SizedBox(
                  width: 230,
                  child: Text('${e.value} '
                      '(${((boardroomWeights[e.value] ?? 0) * 100).round()}%)'),
                ),
                Expanded(
                  child: LinearProgressIndicator(
                    value: ((metrics[e.key] ?? 0) / 100).clamp(0, 1),
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                SizedBox(
                  width: 44,
                  child: Text('${(metrics[e.key] ?? 0).round()}',
                      textAlign: TextAlign.right,
                      style: t.textTheme.labelLarge),
                ),
              ]),
            ),
        ],
      ),
    );
  }
}

/// The business advisor: explains the round from the engine's numbers.
/// With a coach server it asks Claude; otherwise it reads the engine's own
/// feedback. It never tells the student what to decide.
class RoundAdvisorCard extends StatefulWidget {
  const RoundAdvisorCard({
    super.key,
    required this.session,
    required this.round,
    required this.engine,
    required this.previous,
    required this.brief,
  });
  final SimSession session;
  final int round;
  final ScenarioEngine engine;
  final Map<String, double> previous;
  final String brief;

  @override
  State<RoundAdvisorCard> createState() => _RoundAdvisorCardState();
}

class _RoundAdvisorCardState extends State<RoundAdvisorCard> {
  bool _busy = false;
  String? _error;

  RoundAdvice _offline() {
    final rec = widget.session.rounds.firstWhere((r) => r.round == widget.round);
    return offlineRoundAdvice(
      engine: widget.engine,
      result: rec.result,
      previous: widget.previous,
      brief: widget.brief,
      format: formatMetric,
    );
  }

  Future<void> _ask({required bool ai}) async {
    final store = context.storeRead;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final advice = ai
          ? await store
              .remoteCoach(store.coachServer)
              .roundAdvice(
                  coachCaseFor(widget.session,
                          practiceCase:
                              store.practiceCase(widget.session.caseId))
                      .record,
                  widget.round)
          : _offline();
      await store.saveRoundAdvice(widget.session.id, widget.round, advice);
    } on CoachException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final advice = store.roundAdvice(widget.session.id, widget.round);
    final ai = store.coachServer.isSet;
    final t = Theme.of(context);
    return SectionCard(
      title: 'Business advisor',
      subtitle: advice == null
          ? 'Explains what your decisions did. It does not decide for you.'
          : (advice.ai
              ? 'AI advisor · explains the engine\'s numbers'
              : 'Offline advisor · rule-based'),
      child: advice == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(_error!,
                        style: TextStyle(color: t.colorScheme.error)),
                  ),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.tonalIcon(
                    icon: _busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.auto_awesome),
                    label: Text(ai ? 'Ask the AI advisor' : 'Ask the advisor'),
                    onPressed: _busy ? null : () => _ask(ai: ai),
                  ),
                  if (ai && _error != null)
                    OutlinedButton(
                      onPressed: _busy ? null : () => _ask(ai: false),
                      child: const Text('Use the offline advisor'),
                    ),
                ]),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Block('Where you stand', advice.position),
                if (advice.decisions.isNotEmpty) ...[
                  Text('What your decisions did',
                      style: t.textTheme.titleSmall),
                  const SizedBox(height: 4),
                  for (final d in advice.decisions)
                    FeedbackTile(
                      icon: Icons.tune,
                      text: [
                        d.decision,
                        if (d.effect.isNotEmpty) d.effect,
                        if (d.tradeOff.isNotEmpty) 'Trade-off: ${d.tradeOff}',
                      ].join(' '),
                    ),
                  const SizedBox(height: 8),
                ],
                _Block('Market and competitor', advice.market),
                _Block('Concept at work', advice.concept),
                _Block('Watch next', advice.watchNext),
              ],
            ),
    );
  }
}

class _Block extends StatelessWidget {
  const _Block(this.title, this.text);
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    if (text.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 2),
          Text(text),
        ],
      ),
    );
  }
}
