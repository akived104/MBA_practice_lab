import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mba_practice_lab/app.dart';
import 'package:mba_practice_lab/data/app_store.dart';
import 'package:mba_practice_lab/data/coach.dart';
import 'package:mba_practice_lab/data/models.dart';
import 'package:mba_practice_lab/data/news.dart';
import 'package:mba_practice_lab/data/persistence.dart';
import 'package:mba_practice_lab/data/progress.dart';
import 'package:mba_practice_lab/engine/pricing_engine.dart';
import 'package:mba_practice_lab/engine/registry.dart';
import 'package:mba_practice_lab/engine/working_capital_engine.dart';
import 'package:mba_practice_lab/ui/coach_case.dart';
import 'package:mba_practice_lab/ui/screens/coach_screen.dart';
import 'package:mba_practice_lab/ui/screens/session_summary_screen.dart';
import 'package:mba_practice_lab/ui/store_scope.dart';

Future<AppStore> seeded({http.Client? coachClient}) async {
  final kv = MemoryStore();
  final store = AppStore(kv,
      news: NewsService(kv,
          client: () => MockClient((_) async => http.Response('', 500))),
      coachClient: coachClient);
  await store.load();
  await store.signUp(
      email: 'asha@example.com', name: 'Asha', password: 'secret123');
  await store.saveProfile(
      UserProfile(name: 'Asha', role: UserRole.faculty, createdAt: DateTime(2026)));
  await store.generateDemoClass(perScenario: 1);
  return store;
}

SimSession played(AppStore store, String scenarioId) => store.sessions
    .where((s) => s.scenarioId == scenarioId && s.rounds.length >= 2)
    .first;

Widget host(AppStore store, Widget child) => StoreScope(
      store: store,
      child: MaterialApp(
          theme: buildTheme(Brightness.light, const AccessibilityPrefs()),
          home: child),
    );

List<CoachTurn> turns(List<String> texts) => [
      for (var i = 0; i < texts.length; i++)
        CoachTurn(i.isEven ? 'coach' : 'student', texts[i], DateTime(2026)),
    ];

/// Lets mocked HTTP calls complete between frames.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  test('case record and scripts build for every simulation', () async {
    final store = await seeded();
    for (final id in engines.keys) {
      final c = coachCaseFor(played(store, id));
      expect(c.record, contains(c.title), reason: id);
      expect(c.record, contains('## Round detail'), reason: id);
      expect(c.debriefOpening, isNotEmpty, reason: id);
      expect(c.debriefQuestions.length, greaterThanOrEqualTo(3), reason: id);
      expect(c.interviewQuestions.length, 5, reason: id);
      expect(c.takeaways, isNotEmpty, reason: id);
    }
  });

  test('offline debrief asks one scripted question per answer, then wraps up',
      () async {
    final store = await seeded();
    final c = coachCaseFor(played(store, WorkingCapitalEngine.id));
    const coach = OfflineCoach();
    expect(await coach.reply(CoachMode.debrief, c, const []), c.debriefOpening);
    final second = await coach.reply(
        CoachMode.debrief, c, turns([c.debriefOpening, 'Not sure']));
    expect(second, contains('Say a little more'));
    expect(second, endsWith(c.debriefQuestions[0]));
    final wrap = await coach.reply(CoachMode.debrief, c,
        turns([c.debriefOpening, "Let's wrap up with the key takeaways."]));
    expect(wrap, contains('Three takeaways'));
  });

  test('offline interview feedback rewards structure, numbers and a '
      'recommendation', () async {
    final store = await seeded();
    final c = coachCaseFor(played(store, WorkingCapitalEngine.id));
    const coach = OfflineCoach();
    final weak = await coach.feedback(CoachMode.interview, c, turns(['Q', 'Sell more.']));
    final strong = await coach.feedback(CoachMode.interview,
        c,
        turns([
          'Q',
          'First, I would break this down into two buckets: the cash cycle '
              'and growth. Second, receivables at 60 days tie up ₹18 L, so '
              'cutting terms to 45 days frees about ₹4.5 L. The risk is '
              'losing the 20% of customers who rely on credit, because they '
              'are price sensitive. I recommend tightening terms for new '
              'accounts first and checking the effect next month.',
        ]));
    expect(weak.automated, isTrue);
    expect(strong.overall, greaterThan(weak.overall));
    expect(
        () => coach.feedback(CoachMode.interview, c, turns(['Q'])), throwsA(isA<CoachException>()));
  });

  test('remote coach sends the case and turns, and maps errors', () async {
    final requests = <http.Request>[];
    final client = MockClient((r) async {
      requests.add(r);
      if (r.url.path == '/v1/coach') {
        return http.Response(jsonEncode({'reply': 'Why did cash fall?'}), 200);
      }
      if (r.url.path == '/v1/coach/feedback') {
        return http.Response(
            jsonEncode({
              'feedback': {
                'overall': 4,
                'summary': 'Good.',
                'scores': [
                  {'dimension': 'Structure', 'score': 9, 'comment': 'Clear'}
                ],
                'strengths': ['x'],
                'improvements': ['y'],
                'strongerAnswer': 'z',
              }
            }),
            200);
      }
      return http.Response(jsonEncode({'error': 'Too many coach requests.'}), 429);
    });
    final coach = RemoteCoach(
        const CoachServerConfig(url: 'https://coach.test/', accessCode: 'abc'),
        client: client);
    final store = await seeded();
    final c = coachCaseFor(played(store, WorkingCapitalEngine.id));
    expect(await coach.reply(CoachMode.debrief, c, const []),
        'Why did cash fall?');
    final body = jsonDecode(requests.first.body) as Map;
    expect(requests.first.url.toString(), 'https://coach.test/v1/coach');
    expect(requests.first.headers['x-coach-access-code'], 'abc');
    expect(body['mode'], 'debrief');
    expect(body['caseContext'], c.record);
    final fb = await coach.feedback(CoachMode.interview, c, turns(['Q', 'A']));
    expect(fb.overall, 4);
    expect(fb.scores.single.score, 5, reason: 'scores are clamped to 1-5');
    expect(fb.automated, isFalse);

    final failing = RemoteCoach(
        const CoachServerConfig(url: 'https://coach.test/other'),
        client: client);
    await expectLater(
        failing.reply(CoachMode.debrief, c, const []),
        throwsA(isA<CoachException>()
            .having((e) => e.message, 'message', 'Too many coach requests.')));
  });

  test('coach threads are saved per account, backed up and deleted',
      () async {
    final store = await seeded();
    final s = played(store, WorkingCapitalEngine.id);
    final th = CoachThread.start(s.id, store.account!.id, CoachMode.interview)
      ..turns.addAll(turns(['Q', 'A']));
    await store.saveCoachThread(th);
    await store.recordInterviewFeedback(
        th, await const OfflineCoach().feedback(CoachMode.interview, coachCaseFor(s), th.turns));
    expect(store.coachThreadsFor(s.id), hasLength(1));
    final report = ProgressReport.of(store);
    expect(report.mockInterviews, 1);
    expect(report.milestones.firstWhere((m) => m.title == 'Mock interview')
        .achieved, isTrue);

    final backup = store.exportMyData();
    expect((jsonDecode(backup) as Map)['coach'], hasLength(1));
    await store.deleteMyAccount();
    expect(store.myCoachThreads, isEmpty);
  });

  testWidgets('offline debrief conversation in the coach screen',
      (tester) async {
    final store = await tester.runAsync(seeded);
    final s = played(store!, PricingEngine.id);
    await tester.pumpWidget(host(
        store, CoachScreen(sessionId: s.id, mode: CoachMode.debrief)));
    await tester.pumpAndSettle();
    final c = coachCaseFor(s);
    expect(find.text('Offline coach'), findsOneWidget);
    expect(find.text(c.debriefOpening), findsOneWidget);
    await tester.enterText(find.byType(TextField),
        'Price cuts lifted volume 12% but margin fell from ₹40 to ₹31.');
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(find.textContaining(c.debriefQuestions[0]), findsOneWidget);
    expect(store.coachThreadsFor(s.id).single.studentTurns, 1);
  });

  testWidgets('AI mock interview ends with a feedback scorecard',
      (tester) async {
    final client = MockClient((r) async => r.url.path.endsWith('feedback')
        ? http.Response(
            jsonEncode({
              'feedback': {
                'overall': 3,
                'summary': 'Clear structure, light on numbers.',
                'scores': [
                  {'dimension': 'Structure', 'score': 4, 'comment': 'Good'},
                  {
                    'dimension': 'Quantitative reasoning',
                    'score': 2,
                    'comment': 'Few numbers'
                  },
                ],
                'strengths': ['You led with a hypothesis.'],
                'improvements': ['Size the cash gap.'],
                'strongerAnswer': 'I recommend tightening credit terms.',
              }
            }),
            200)
        : http.Response(
            jsonEncode({'reply': 'Our client is a snack maker. How would you '
                'approach this?'}),
            200));
    final store = await tester.runAsync(() => seeded(coachClient: client));
    await tester.runAsync(() => store!
        .saveCoachServer(const CoachServerConfig(url: 'https://coach.test')));
    final s = played(store!, WorkingCapitalEngine.id);
    await tester.pumpWidget(host(
        store, CoachScreen(sessionId: s.id, mode: CoachMode.interview)));
    await settle(tester);
    expect(find.text('AI coach (Claude)'), findsOneWidget);
    expect(find.textContaining('Our client is a snack maker'), findsOneWidget);
    await tester.enterText(
        find.byType(TextField), 'First I would look at the cash cycle.');
    await tester.tap(find.byTooltip('Send'));
    await settle(tester);
    await tester.tap(find.text('End and get feedback'));
    await settle(tester);
    expect(store.coachThreadsFor(s.id).single.feedback?.overall, 3);
    await tester.scrollUntilVisible(find.text('Size the cash gap.'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Interview feedback · 3/5'), findsOneWidget);
    expect(find.text('Size the cash gap.'), findsOneWidget);
    expect(store.coachThreadsFor(s.id).single.usedAi, isTrue);
  });

  testWidgets('a failed AI reply offers the offline coach', (tester) async {
    final client = MockClient((_) async => throw Exception('offline'));
    final store = await tester.runAsync(() => seeded(coachClient: client));
    await tester.runAsync(() => store!
        .saveCoachServer(const CoachServerConfig(url: 'https://coach.test')));
    final s = played(store!, WorkingCapitalEngine.id);
    await tester.pumpWidget(host(
        store, CoachScreen(sessionId: s.id, mode: CoachMode.debrief)));
    await settle(tester);
    expect(find.textContaining('Could not reach the AI coach'), findsOneWidget);
    await tester.tap(find.text('Continue with the offline coach'));
    await tester.pumpAndSettle();
    expect(find.text(coachCaseFor(s).debriefOpening), findsOneWidget);
  });

  testWidgets('the summary screen offers the coach', (tester) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = await tester.runAsync(seeded);
    final s = store!.sessions.firstWhere(
        (x) => x.status == SessionStatus.completed);
    await tester.pumpWidget(host(store, SessionSummaryScreen(sessionId: s.id)));
    await tester.pumpAndSettle();
    expect(find.text('AI case coach'), findsOneWidget);
    expect(find.text('Mock interview on this case'), findsOneWidget);
  });
}
