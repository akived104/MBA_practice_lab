import '../engine/engine.dart';
import 'coach.dart';

/// One decision the advisor comments on.
class AdvisedDecision {
  const AdvisedDecision(this.decision, this.effect, this.tradeOff);
  final String decision;
  final String effect;
  final String tradeOff;

  Map<String, dynamic> toJson() =>
      {'decision': decision, 'effect': effect, 'tradeOff': tradeOff};
  factory AdvisedDecision.fromJson(Map<String, dynamic> j) => AdvisedDecision(
      j['decision'] as String? ?? '',
      j['effect'] as String? ?? '',
      j['tradeOff'] as String? ?? '');
}

/// The business advisor's reading of one round: where the company stands,
/// what each decision did, what the market did, the concept at work and
/// what to watch next. It explains; it never tells the student what to do.
class RoundAdvice {
  RoundAdvice({
    required this.position,
    required this.decisions,
    required this.market,
    required this.concept,
    required this.watchNext,
    required this.ai,
  });

  final String position;
  final List<AdvisedDecision> decisions;
  final String market;
  final String concept;
  final String watchNext;

  /// True when Claude wrote it; false for the rule-based advisor.
  final bool ai;

  Map<String, dynamic> toJson() => {
        'position': position,
        'decisions': [for (final d in decisions) d.toJson()],
        'market': market,
        'concept': concept,
        'watchNext': watchNext,
        'ai': ai,
      };

  factory RoundAdvice.fromJson(Map<String, dynamic> j, {bool? ai}) =>
      RoundAdvice(
        position: j['position'] as String? ?? '',
        decisions: [
          for (final d in (j['decisions'] as List? ?? const []))
            AdvisedDecision.fromJson((d as Map).cast())
        ],
        market: j['market'] as String? ?? '',
        concept: j['concept'] as String? ?? '',
        watchNext: j['watchNext'] as String? ?? '',
        ai: ai ?? (j['ai'] as bool? ?? false),
      );
}

/// Rule-based advisor built from the engine's own feedback, so the round
/// screen has an advisor card without a coach server.
RoundAdvice offlineRoundAdvice({
  required ScenarioEngine engine,
  required RoundResult result,
  required Map<String, double> previous,
  required String brief,
  required String Function(MetricFormat, double) format,
}) {
  final heads = engine.metrics.where((m) => m.headline).toList();
  final moves = <String>[];
  for (final m in heads.take(3)) {
    final label = moves.isEmpty ? m.label : m.label.toLowerCase();
    final now = result.metrics[m.key] ?? 0;
    final before = previous[m.key];
    final value = format(m.format, now);
    if (before == null || (now - before).abs() < 1e-9) {
      moves.add('$label is $value');
    } else {
      final up = now > before;
      moves.add('$label ${up ? 'rose' : 'fell'} to $value');
    }
  }
  final outcome = result.outcome.map((f) => f.text).toList();
  final concept = result.concept.map((f) => f.text).toList();
  final market = [
    for (final m in result.messages)
      if (m.urgent || m.role.toLowerCase().contains('market')) m.text
  ];
  return RoundAdvice(
    position: '${moves.join(', ')}.',
    decisions: [
      for (final t in outcome.take(3)) AdvisedDecision(t, '', ''),
    ],
    market: market.isNotEmpty
        ? market.first
        : (result.messages.isNotEmpty
            ? result.messages.first.text
            : 'No new market signal this round.'),
    concept: concept.isNotEmpty ? concept.first : brief,
    watchNext: result.warnings.isNotEmpty
        ? result.warnings.first
        : 'Check whether the trend in ${heads.first.label.toLowerCase()} '
            'holds next round, and what would reverse it.',
    ai: false,
  );
}

extension RoundAdvisorRemote on RemoteCoach {
  Future<RoundAdvice> roundAdvice(String record, int round) async {
    final j = await postJson('/v1/coach/round',
        {'caseContext': record, 'round': round});
    return RoundAdvice.fromJson((j['advice'] as Map).cast(), ai: true);
  }
}
