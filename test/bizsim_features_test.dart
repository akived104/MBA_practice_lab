import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mba_practice_lab/data/app_store.dart';
import 'package:mba_practice_lab/data/coach.dart';
import 'package:mba_practice_lab/data/leaderboard.dart';
import 'package:mba_practice_lab/data/persistence.dart';
import 'package:mba_practice_lab/data/round_advisor.dart';
import 'package:mba_practice_lab/engine/registry.dart';
import 'package:mba_practice_lab/ui/widgets/common.dart';

import 'coach_test.dart' show seeded;

void main() {
  test('leaderboard ranks finished attempts best first', () async {
    final store = await seeded();
    final rows = leaderboard(store.sessions, 'price-volume-dilemma',
        currentUserId: store.auth.currentId);
    expect(rows, isNotEmpty);
    for (var i = 1; i < rows.length; i++) {
      expect(rows[i - 1].score, greaterThanOrEqualTo(rows[i].score));
    }
    expect(leaderboardRule(engineFor('price-volume-dilemma')).label, startsWith('Final'));
    expect(
        leaderboard(store.sessions, 'price-volume-dilemma',
            currentUserId: null, includeSamples: false),
        isEmpty);
  });

  test('offline advisor explains a round from the engine output', () async {
    final store = await seeded();
    final s = store.sessions.firstWhere((x) => x.scenarioId == 'price-volume-dilemma');
    final engine = engineFor(s.scenarioId);
    final a = offlineRoundAdvice(
      engine: engine,
      result: s.rounds[1].result,
      previous: s.rounds[0].result.metrics,
      brief: 'brief',
      format: formatMetric,
    );
    expect(a.ai, isFalse);
    expect(a.position.toLowerCase(), contains('profit'));
    await store.saveRoundAdvice(s.id, 2, a);
    expect(store.roundAdvice(s.id, 2)!.position, a.position);
  });

  test('remote advisor posts the case record and round', () async {
    late Map body;
    final client = MockClient((req) async {
      expect(req.url.path, '/v1/coach/round');
      body = jsonDecode(req.body) as Map;
      return http.Response(
          jsonEncode({
            'advice': {
              'position': 'P', 'decisions': [
                {'decision': 'Price', 'effect': 'E', 'tradeOff': 'T'}
              ], 'market': 'M', 'concept': 'C', 'watchNext': 'W'
            }
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    final coach = RemoteCoach(
        const CoachServerConfig(url: 'https://coach.test', accessCode: ''),
        client: client);
    final a = await coach.roundAdvice('Record', 3);
    expect(body['round'], 3);
    expect(a.ai, isTrue);
    expect(a.decisions.single.tradeOff, 'T');
  });

  test('round advice persists across a reload', () async {
    final kv = MemoryStore();
    final store = AppStore(kv);
    await store.load();
    await store.saveRoundAdvice('s1', 2, RoundAdvice(
        position: 'P', decisions: const [], market: 'M', concept: 'C',
        watchNext: 'W', ai: true));
    final again = AppStore(kv);
    await again.load();
    expect(again.roundAdvice('s1', 2)!.ai, isTrue);
    expect(again.roundAdvice('s1', 3), isNull);
  });
}
