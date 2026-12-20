import '../engine/engine.dart';
import '../engine/registry.dart';
import 'models.dart';

/// One finished attempt on the leaderboard.
class LeaderboardEntry {
  const LeaderboardEntry({
    required this.session,
    required this.score,
    required this.isMine,
  });
  final SimSession session;
  final double score;
  final bool isMine;
}

/// How a scenario's attempts are ranked.
class LeaderboardRule {
  const LeaderboardRule(this.label, this.format, this.higherIsBetter);
  final String label;
  final MetricFormat format;
  final bool higherIsBetter;
}

/// Scenarios that score decision quality every round are ranked by the
/// average across rounds (the BizSim measure). Others are ranked by the
/// final value of their first headline metric.
LeaderboardRule leaderboardRule(ScenarioEngine engine) {
  if (engine.metrics.any((m) => m.key == 'decisionQuality')) {
    return const LeaderboardRule(
        'Average decision quality', MetricFormat.score, true);
  }
  final m = engine.metrics.firstWhere((x) => x.headline,
      orElse: () => engine.metrics.first);
  return LeaderboardRule('Final ${m.label.toLowerCase()}', m.format,
      m.higherIsBetter);
}

double? attemptScore(ScenarioEngine engine, SimSession s) {
  if (s.rounds.length < engine.roundCount) return null;
  if (engine.metrics.any((m) => m.key == 'decisionQuality')) {
    final v = [for (final r in s.rounds) r.result.metrics['decisionQuality'] ?? 0];
    return v.reduce((a, b) => a + b) / v.length;
  }
  final m = engine.metrics.firstWhere((x) => x.headline,
      orElse: () => engine.metrics.first);
  return s.rounds.last.result.metrics[m.key];
}

/// Ranks finished attempts of [scenarioId], best first. Each person's best
/// attempt counts once. Sample (demo) attempts are kept only if asked.
List<LeaderboardEntry> leaderboard(
  Iterable<SimSession> sessions,
  String scenarioId, {
  required String? currentUserId,
  bool includeSamples = true,
}) {
  final engine = engineFor(scenarioId);
  final rule = leaderboardRule(engine);
  final best = <String, LeaderboardEntry>{};
  for (final s in sessions) {
    if (s.scenarioId != scenarioId) continue;
    if (s.demo && !includeSamples) continue;
    final score = attemptScore(engine, s);
    if (score == null) continue;
    final who = s.demo ? 'demo:${s.studentName}' : 'user:${s.ownerId}';
    final e = LeaderboardEntry(
        session: s,
        score: score,
        isMine: !s.demo && s.ownerId == currentUserId);
    final prev = best[who];
    final better = prev == null ||
        (rule.higherIsBetter ? score > prev.score : score < prev.score);
    if (better) best[who] = e;
  }
  final list = best.values.toList()
    ..sort((a, b) => rule.higherIsBetter
        ? b.score.compareTo(a.score)
        : a.score.compareTo(b.score));
  return list;
}
