import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mba_practice_lab/app.dart';
import 'package:mba_practice_lab/data/app_store.dart';
import 'package:mba_practice_lab/data/models.dart';
import 'package:mba_practice_lab/data/news.dart';
import 'package:mba_practice_lab/data/persistence.dart';
import 'package:mba_practice_lab/engine/registry.dart';
import 'package:mba_practice_lab/ui/screens/compare_screen.dart';
import 'package:mba_practice_lab/ui/screens/debrief_screen.dart';
import 'package:mba_practice_lab/ui/screens/discover_screen.dart';
import 'package:mba_practice_lab/ui/screens/faculty/faculty_screen.dart';
import 'package:mba_practice_lab/ui/screens/faculty/review_screen.dart';
import 'package:mba_practice_lab/ui/screens/portfolio_screen.dart';
import 'package:mba_practice_lab/ui/screens/prepare_screen.dart';
import 'package:mba_practice_lab/ui/screens/round_result_screen.dart';
import 'package:mba_practice_lab/ui/screens/session_summary_screen.dart';
import 'package:mba_practice_lab/ui/screens/insights_screen.dart';
import 'package:mba_practice_lab/ui/screens/progress_screen.dart';
import 'package:mba_practice_lab/ui/screens/workspace_screen.dart';
import 'package:mba_practice_lab/ui/store_scope.dart';

const sizes = {'phone': Size(390, 844), 'desktop': Size(1440, 900)};

Future<void> setSize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Widget host(AppStore store, Widget child) => StoreScope(
      store: store,
      child: MaterialApp(theme: buildTheme(Brightness.light, const AccessibilityPrefs()), home: child),
    );

Future<AppStore> seeded() async {
  final kv = MemoryStore();
  final store = AppStore(kv,
      news: NewsService(kv,
          client: () => MockClient((_) async => http.Response('', 500))));
  await store.load();
  await store.signUp(
      email: 'asha@example.com', name: 'Asha', password: 'secret123');
  await store.saveProfile(UserProfile(
      name: 'Asha', role: UserRole.faculty, createdAt: DateTime(2026)));
  await store.generateDemoClass(perScenario: 2);
  return store;
}

void main() {
  for (final entry in sizes.entries) {
    testWidgets('onboarding to home (${entry.key})', (tester) async {
      await setSize(tester, entry.value);
      final store = AppStore(MemoryStore());
      await store.load();
      await tester.pumpWidget(PracticeLabApp(store: store));
      expect(find.text('Create account'), findsOneWidget);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Asha');
      await tester.enterText(fields.at(1), 'asha@example.com');
      await tester.enterText(fields.at(2), 'secret123');
      await tester.enterText(fields.at(3), 'secret123');
      await tester.ensureVisible(find.text('Create account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create account'));
      await tester.runAsync(() => Future<void>.delayed(
          const Duration(milliseconds: 300)));
      await tester.pumpAndSettle();
      expect(store.account?.email, 'asha@example.com');
      await tester.tap(find.text('Get started'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Asha');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      expect(store.profile?.name, 'Asha');
      expect(find.text('Welcome back, Asha'), findsOneWidget);
    });

    testWidgets('every main screen renders without layout errors (${entry.key})',
        (tester) async {
      await setSize(tester, entry.value);
      final store = await seeded();
      final demo = store.sessions.first;
      final fresh = await store.startSession(
          scenarioId: demo.scenarioId, seed: 1);

      final screens = <Widget>[
        const DiscoverScreen(),
        PrepareScreen(sessionId: fresh.id),
        RoundResultScreen(sessionId: demo.id, round: 1),
        DebriefScreen(sessionId: demo.id),
        SessionSummaryScreen(sessionId: demo.id),
        CompareScreen(aId: store.sessions[0].id, bId: store.sessions[1].id),
        PortfolioEditorScreen(sessionId: demo.id),
        const PortfolioScreen(),
        const InsightsScreen(),
        const InsightPostScreen(postId: 'erp-tools'),
        const ProgressScreen(),
        const FacultyScreen(),
        ReviewScreen(sessionId: demo.id),
      ];
      for (final s in screens) {
        await tester.pumpWidget(host(store, s));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '${s.runtimeType}');
      }

      // Workspace, after the plan is recorded.
      await store.savePlan(
          fresh.id,
          const SessionPlan(
              objective: 'o', assumptions: 'a', strategy: 's'));
      await tester.pumpWidget(host(store, WorkspaceScreen(sessionId: fresh.id)));
      await tester.pumpAndSettle();
      expect(find.text('Review and lock'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('locking a round from the workspace runs the engine',
      (tester) async {
    await setSize(tester, const Size(1440, 900));
    final store = AppStore(MemoryStore());
    await store.load();
    await store.signUp(
        email: 'asha@example.com', name: 'Asha', password: 'secret123');
    await store.saveProfile(UserProfile(name: 'Asha', createdAt: DateTime(2026)));
    final s = await store.startSession(
        scenarioId: engines.keys.first, seed: 3);
    await store.savePlan(
        s.id, const SessionPlan(objective: 'o', assumptions: 'a', strategy: 's'));
    await store.saveDraft(s.id,
        journal: const JournalEntry(
          objective: 'Stay liquid',
          informationUsed: ['balance'],
          assumptions: 'Collections on time',
          rejectedAlternative: 'Net 90',
          expectation: 'Cash up',
          predictedValue: 1700000,
        ));
    await tester.pumpWidget(host(store, WorkspaceScreen(sessionId: s.id)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review and lock'));
    await tester.pumpAndSettle();
    expect(find.text('Lock and run'), findsOneWidget);
    await tester.tap(find.text('Lock and run'));
    await tester.pumpAndSettle();
    expect(store.session(s.id)!.rounds.length, 1);
    expect(find.text('Expected versus actual'), findsOneWidget);
  });

  for (final entry in sizes.entries) {
    testWidgets('every simulation\'s workspace and results render '
        '(${entry.key})', (tester) async {
      await setSize(tester, entry.value);
      final store = AppStore(MemoryStore());
      await store.load();
      await store.signUp(
          email: 'asha@example.com', name: 'Asha', password: 'secret123');
      await store
          .saveProfile(UserProfile(name: 'Asha', createdAt: DateTime(2026)));
      for (final e in engines.values) {
        final s = await store.startSession(scenarioId: e.scenarioId, seed: 5);
        await store.savePlan(s.id,
            const SessionPlan(objective: 'o', assumptions: 'a', strategy: 's'));
        await tester.pumpWidget(host(store, WorkspaceScreen(sessionId: s.id)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: e.scenarioId);
        final fresh = store.session(s.id)!;
        await store.submitRound(
            sessionId: s.id,
            round: 1,
            decisions: e.defaultDecisions(
                fresh.currentState, 1, fresh.conditions),
            journal: const JournalEntry(
              objective: 'o',
              informationUsed: ['x'],
              assumptions: 'a',
              rejectedAlternative: 'r',
              expectation: 'e',
              predictedValue: 1,
            ));
        await tester
            .pumpWidget(host(store, RoundResultScreen(sessionId: s.id, round: 1)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: e.scenarioId);
      }
    });
  }
}
