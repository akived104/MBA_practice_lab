import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mba_practice_lab/app.dart';
import 'package:mba_practice_lab/data/app_store.dart';
import 'package:mba_practice_lab/data/coach.dart';
import 'package:mba_practice_lab/data/models.dart';
import 'package:mba_practice_lab/data/persistence.dart';
import 'package:mba_practice_lab/data/practice_coach.dart';
import 'package:mba_practice_lab/engine/working_capital_engine.dart';
import 'package:mba_practice_lab/ui/agent_snapshot.dart';
import 'package:mba_practice_lab/ui/coach_case.dart';
import 'package:mba_practice_lab/ui/screens/coach_screen.dart';
import 'package:mba_practice_lab/ui/screens/practice_coach_screen.dart';
import 'package:mba_practice_lab/ui/store_scope.dart';

import 'store_test.dart' show playAll, started;

Future<AppStore> storeWithAttempt({http.Client? coachClient}) async {
  final store = AppStore(MemoryStore(), coachClient: coachClient);
  await store.load();
  await store.signUp(
      email: 'asha@example.com', name: 'Asha', password: 'secret123');
  await store.saveProfile(UserProfile(
      name: 'Asha', subjects: const ['finance'], createdAt: DateTime(2026)));
  final s = await started(store);
  await playAll(store, s);
  return store;
}

Widget host(AppStore store, Widget child) => StoreScope(
      store: store,
      child: MaterialApp(
          theme: buildTheme(Brightness.light, const AccessibilityPrefs()),
          home: child),
    );

void main() {
  test('learner snapshot carries engine figures, ids and records', () async {
    final store = await storeWithAttempt();
    final snap = learnerSnapshot(store);
    // It must survive JSON encoding, as it is sent to the coach server.
    final j = jsonDecode(jsonEncode(snap)) as Map;
    final attempt = (j['attempts'] as List).single as Map;
    expect(attempt['scenarioId'], WorkingCapitalEngine.id);
    expect(attempt['record'], contains('## Round detail'));
    expect(attempt['result'], contains('→'));
    final sims = (j['simulations'] as List).cast<Map>();
    expect(sims.map((s) => s['id']), contains(WorkingCapitalEngine.id));
    expect((j['concepts'] as List), isNotEmpty);
    expect((j['progress'] as Map)['index'], isA<int>());
    expect(jsonEncode(snap).length, lessThan(300000));
  });

  test('offline practice coach plans, drills and records a score', () async {
    final store = await storeWithAttempt();
    const coach = OfflinePracticeCoach();
    final first = await coach.respond(learnerSnapshot(store), const []);
    final plan = first.actions.single;
    expect(plan.type, 'plan');
    expect(plan.steps.map((s) => s.kind), contains('boardroom'));
    expect(plan.steps.map((s) => s.kind), contains('simulation'));

    await store.addPracticeTurn(AgentTurn('coach', first.text, DateTime.now(),
        actions: first.actions));
    await store.addPracticeTurn(
        AgentTurn('student', 'Drill me on my weakest concept', DateTime.now()));
    final drill = await coach.respond(
        learnerSnapshot(store), store.practiceCoach.turns);
    expect(drill.text, startsWith('Drill:'));
    await store.addPracticeTurn(AgentTurn('coach', drill.text, DateTime.now()));
    await store.addPracticeTurn(AgentTurn(
        'student',
        'It is the days cash is tied up: 45 debtor days plus 30 stock days '
            'minus 20 creditor days, so 55 days. Because faster collection '
            'frees cash, I would tighten credit terms.',
        DateTime.now()));
    final scored = await coach.respond(
        learnerSnapshot(store), store.practiceCoach.turns);
    final action = scored.actions.single;
    expect(action.type, 'drill_score');
    expect(action.score, greaterThanOrEqualTo(4));
    await store.addPracticeTurn(AgentTurn('coach', scored.text, DateTime.now(),
        actions: scored.actions));
    expect(store.practiceCoach.drills, hasLength(1));

    await store.savePracticePlan(SavedPlan(
        title: plan.title,
        summary: plan.summary,
        steps: plan.steps,
        savedAt: DateTime.now()));
    await store.togglePlanStep(0);
    expect(store.practiceCoach.plan!.done, {0});
    final backup = jsonDecode(store.exportMyData()) as Map;
    expect((backup['practiceCoach'] as Map)['drills'], hasLength(1));
  });

  test('remote practice coach sends the snapshot and parses actions',
      () async {
    late Map body;
    final client = MockClient((req) async {
      body = jsonDecode(req.body) as Map;
      expect(req.url.path, '/v1/agent');
      return http.Response(
          jsonEncode({
            'reply': 'Try Pricing next.',
            'actions': [
              {'type': 'open_simulation', 'scenarioId': 'pricing', 'reason': 'New'}
            ],
            'looked': ['get_learner_overview'],
          }),
          200,
          headers: {'content-type': 'application/json'});
    });
    final store = await storeWithAttempt(coachClient: client);
    await store.saveCoachServer(
        const CoachServerConfig(url: 'https://coach.test'));
    final backend = store.practiceBackend();
    expect(backend.isAi, isTrue);
    final reply = await backend.respond(learnerSnapshot(store), [
      AgentTurn('coach', 'Hi', DateTime(2026), actions: const [
        AgentAction(type: 'plan', title: 'P', steps: [PlanStep(kind: 'drill')])
      ]),
      AgentTurn('student', 'What next?', DateTime(2026)),
    ]);
    expect(reply.actions.single.scenarioId, 'pricing');
    expect(body['learner'], isA<Map>());
    expect((body['turns'] as List).first['text'],
        contains('[Shown: practice plan "P" with 1 steps]'));
  });

  test('board assessment weights decision quality 30/20/20/20/10', () {
    final fb = InterviewFeedback.fromBoardroomJson({
      'summary': 'S',
      'scores': [
        {'dimension': 'Financial performance', 'score': 5, 'comment': ''},
        {'dimension': 'Market performance', 'score': 1, 'comment': ''},
        {'dimension': 'Operational efficiency', 'score': 1, 'comment': ''},
        {'dimension': 'Strategic decision-making', 'score': 1, 'comment': ''},
        {'dimension': 'Risk management', 'score': 1, 'comment': ''},
      ],
      'boardNotes': [
        {'member': 'CFO', 'note': 'Good on cash.'}
      ],
      'strengths': [],
      'improvements': [],
      'nextMove': 'M',
    });
    expect(fb.decisionQuality, 30);
    expect(fb.boardNotes.single.member, 'CFO');
    final round = InterviewFeedback.fromJson(fb.toJson());
    expect(round.decisionQuality, 30);
    expect(round.boardNotes, hasLength(1));
  });

  test('offline Boardroom Challenge asks each board member and scores',
      () async {
    final store = await storeWithAttempt();
    final s = store.mySessions.single;
    final c = coachCaseFor(s);
    const coach = OfflineCoach();
    final opening = await coach.reply(CoachMode.boardroom, c, const []);
    expect(opening, contains('CFO Priya Menon'));
    final next = await coach.reply(CoachMode.boardroom, c,
        [CoachTurn('coach', opening, DateTime(2026)), CoachTurn('student', 'A', DateTime(2026))]);
    expect(next, startsWith('CMO'));
    final fb = await coach.feedback(CoachMode.boardroom, c, [
      CoachTurn('student',
          'Cash fell to ₹3 L because I raised inventory; the risk was a stock-out, so I kept a buffer.',
          DateTime(2026))
    ]);
    expect(fb.decisionQuality, isNotNull);
    expect(fb.scores, hasLength(5));
  });

  testWidgets('practice coach screen shows and saves an offline plan',
      (tester) async {
    final store = await tester.runAsync(storeWithAttempt);
    await tester.pumpWidget(host(store!, const PracticeCoachScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Your next practice steps'), findsOneWidget);
    await tester.tap(find.text('Save this plan'));
    await tester.pumpAndSettle();
    expect(find.text('My plan: Your next practice steps'), findsOneWidget);
    expect(store.practiceCoach.plan, isNotNull);
  });

  testWidgets('boardroom button opens the challenge', (tester) async {
    final store = await tester.runAsync(storeWithAttempt);
    final s = store!.mySessions.single;
    await tester.pumpWidget(host(store,
        Scaffold(body: SingleChildScrollView(child: CoachLauncherCard(sessionId: s.id)))));
    await tester.tap(find.text('Boardroom Challenge'));
    await tester.pumpAndSettle();
    expect(find.textContaining('CFO Priya Menon'), findsOneWidget);
    expect(find.text("End and get the board's assessment"), findsOneWidget);
  });
}
