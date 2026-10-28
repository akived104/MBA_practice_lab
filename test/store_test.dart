import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mba_practice_lab/data/app_store.dart';
import 'package:mba_practice_lab/data/models.dart';
import 'package:mba_practice_lab/data/persistence.dart';
import 'package:mba_practice_lab/engine/registry.dart';
import 'package:mba_practice_lab/engine/working_capital_engine.dart';

const journal = JournalEntry(
  objective: 'Keep enough cash',
  informationUsed: ['balance'],
  assumptions: 'Collections arrive on schedule',
  rejectedAlternative: 'Longer terms',
  expectation: 'Cash rises slightly',
  predictedValue: 1600000,
  confidence: 3,
);

const plan = SessionPlan(
    objective: 'Stay liquid', assumptions: 'Stable demand', strategy: 'Steady');

Future<AppStore> newStore([MemoryStore? kv]) async {
  final s = AppStore(kv ?? MemoryStore());
  await s.load();
  await s.signUp(email: 'asha@example.com', name: 'Asha', password: 'secret123');
  await s.saveProfile(UserProfile(name: 'Asha', createdAt: DateTime(2026)));
  return s;
}

Future<SimSession> started(AppStore store, {String? assignmentId}) async {
  final s = await store.startSession(
      scenarioId: WorkingCapitalEngine.id, seed: 42, assignmentId: assignmentId);
  await store.savePlan(s.id, plan);
  return s;
}

Future<void> playAll(AppStore store, SimSession s) async {
  final engine = engineFor(s.scenarioId);
  for (var r = 1; r <= engine.roundCount; r++) {
    await store.submitRound(
        sessionId: s.id,
        round: r,
        decisions: Map.of(store.session(s.id)!.draftDecisions),
        journal: journal);
    await store.savePostReflection(s.id, r,
        const PostReflection(assumptionFailed: 'x', nextAdjustment: 'y'));
  }
}

void main() {
  test('journal must be complete before a round can be locked', () async {
    final store = await newStore();
    final s = await started(store);
    expect(
        () => store.submitRound(
            sessionId: s.id,
            round: 1,
            decisions: s.draftDecisions,
            journal: const JournalEntry(objective: 'only this')),
        throwsA(isA<SubmissionException>()));
  });

  test('a round cannot be submitted twice or out of order', () async {
    final store = await newStore();
    final s = await started(store);
    await store.submitRound(
        sessionId: s.id, round: 1, decisions: s.draftDecisions, journal: journal);
    // Duplicate.
    await expectLater(
        store.submitRound(
            sessionId: s.id,
            round: 1,
            decisions: s.draftDecisions,
            journal: journal),
        throwsA(isA<SubmissionException>()));
    // Next round blocked until the reflection is recorded.
    await expectLater(
        store.submitRound(
            sessionId: s.id,
            round: 2,
            decisions: store.session(s.id)!.draftDecisions,
            journal: journal),
        throwsA(isA<SubmissionException>()));
    expect(store.session(s.id)!.rounds.length, 1);
  });

  test('invalid decisions are rejected by the engine', () async {
    final store = await newStore();
    final s = await started(store);
    await expectLater(
        store.submitRound(
            sessionId: s.id,
            round: 1,
            decisions: {...s.draftDecisions, 'borrow': 99999999.0},
            journal: journal),
        throwsA(isA<SubmissionException>()));
  });

  test('full session, debrief requirements and persistence round trip',
      () async {
    final kv = MemoryStore();
    final store = await newStore(kv);
    final s = await started(store);
    await playAll(store, s);
    expect(store.session(s.id)!.status, SessionStatus.debrief);

    await expectLater(
        store.completeSession(s.id), throwsA(isA<SubmissionException>()));
    final engine = engineFor(s.scenarioId);
    await store.saveDebrief(
        s.id,
        Debrief(
          reflections: {
            for (var i = 0; i < engine.debriefQuestions.length; i++) i: 'a'
          },
          memo: List.filled(120, 'word').join(' '),
          transferChoice: 1,
          transferAnswer: 'because',
          doDifferently: 'borrow earlier',
        ));
    await store.completeSession(s.id);
    expect(store.session(s.id)!.status, SessionStatus.completed);

    // Reload from the same storage: the attempt is fully recovered.
    final reloaded = AppStore(kv);
    await reloaded.load();
    final r = reloaded.session(s.id)!;
    expect(r.rounds.length, engine.roundCount);
    expect(r.scenarioVersion, engine.version);
    expect(r.rounds.last.result.metrics,
        store.session(s.id)!.rounds.last.result.metrics);
  });

  test('replay under the same conditions reproduces identical outcomes',
      () async {
    final store = await newStore();
    final a = await started(store);
    await playAll(store, a);
    final b = await store.startReplay(store.session(a.id)!, sameConditions: true);
    await store.savePlan(b.id, plan);
    final engine = engineFor(a.scenarioId);
    for (var r = 1; r <= engine.roundCount; r++) {
      await store.submitRound(
          sessionId: b.id,
          round: r,
          decisions: store.session(a.id)!.rounds[r - 1].decisions,
          journal: journal);
      await store.savePostReflection(b.id, r,
          const PostReflection(assumptionFailed: 'x', nextAdjustment: 'y'));
    }
    for (var r = 0; r < engine.roundCount; r++) {
      expect(store.session(b.id)!.rounds[r].result.metrics,
          store.session(a.id)!.rounds[r].result.metrics);
    }
  });

  test('faculty facilitation controls gate submissions', () async {
    final store = await newStore();
    final course = Course(
        id: 'c1', name: 'Finance', code: 'F1', cohort: '', createdAt: DateTime(2026));
    await store.saveCourse(course);
    final a = Assignment(
      id: 'a1',
      courseId: 'c1',
      scenarioId: WorkingCapitalEngine.id,
      title: 'WC',
      dueDate: DateTime(2030),
      maxAttempts: 1,
      openRounds: 1,
      createdAt: DateTime(2026),
    );
    await store.saveAssignment(a);
    final s = await started(store, assignmentId: 'a1');

    a.status = AssignmentStatus.paused;
    await store.saveAssignment(a);
    expect(store.submissionBlocker(store.session(s.id)!), contains('paused'));

    a.status = AssignmentStatus.open;
    await store.saveAssignment(a);
    await store.submitRound(
        sessionId: s.id, round: 1, decisions: s.draftDecisions, journal: journal);
    await store.savePostReflection(
        s.id, 1, const PostReflection(assumptionFailed: 'x', nextAdjustment: 'y'));
    expect(store.submissionBlocker(store.session(s.id)!),
        contains('not been opened'));

    // Attempt limit.
    await expectLater(
        store.startSession(scenarioId: WorkingCapitalEngine.id, assignmentId: 'a1'),
        throwsA(isA<SubmissionException>()));

    // Feedback released after the debrief by default.
    expect(store.automatedFeedbackVisible(store.session(s.id)!), isFalse);
  });

  test('a changed model version blocks new rounds on old attempts', () async {
    final store = await newStore();
    final s = await started(store);
    final old = SimSession.fromJson({
      ...store.session(s.id)!.toJson(),
      'id': 'old',
      'scenarioVersion': '0.9.0',
    });
    // Data saved by an older build of the app.
    final kv = MemoryStore();
    await kv.write('sessions', '[${_json(old)}]');
    final other = AppStore(kv);
    await other.load();
    expect(other.submissionBlocker(other.session('old')!), contains('version'));
  });

  test('demo class generation and data deletion', () async {
    final store = await newStore();
    final n = await store.generateDemoClass(perScenario: 3);
    expect(n, engines.length * 3);
    expect(store.sessions.where((s) => s.demo).length, engines.length * 3);
    expect(store.mySessions, isEmpty);
    await store.deleteAllData();
    expect(store.profile, isNull);
    expect(store.sessions, isEmpty);
  });

  test('weak concepts cite the evidence behind them', () async {
    final store = await newStore();
    final p = store.profile!;
    await store.saveProfile(p.copyWith(diagnostics: {
      'finance': DiagnosticResult('finance', {0: 0, 1: 0, 2: 1}, DateTime(2026)),
    }));
    final weak = store.weakConcepts();
    expect(weak.map((w) => w.conceptId), contains('profit-vs-cash'));
    expect(weak.first.evidence, isNotEmpty);
  });

  test('accounts: passwords are hashed and progress is per account',
      () async {
    final kv = MemoryStore();
    final store = await newStore(kv);
    final mine = await started(store);
    final stored = await kv.read('accounts');
    expect(stored, isNot(contains('secret123')));

    expect(
        () => store.signUp(
            email: 'ASHA@example.com', name: 'Dup', password: 'secret123'),
        throwsA(isA<AuthException>()));
    expect(
        () => store.signUp(email: 'ravi@example.com', name: 'R', password: 'short'),
        throwsA(isA<AuthException>()));

    await store.logOut();
    expect(store.profile, isNull);
    await store.signUp(
        email: 'ravi@example.com', name: 'Ravi', password: 'another123');
    expect(store.mySessions, isEmpty);
    await store.logOut();

    expect(() => store.logIn('asha@example.com', 'wrong-pass1'),
        throwsA(isA<AuthException>()));
    await store.logIn(' Asha@Example.com ', 'secret123');
    expect(store.mySessions.map((s) => s.id), [mine.id]);

    // A fresh store on the same device remembers who is logged in.
    final again = AppStore(kv);
    await again.load();
    expect(again.account?.email, 'asha@example.com');
    expect(again.profile?.name, 'Asha');
  });

  test('a backup restores progress into another device', () async {
    final store = await newStore();
    final s = await started(store);
    await playAll(store, s);
    final backup = store.exportMyData();

    final other = AppStore(MemoryStore());
    await other.load();
    await other.signUp(
        email: 'asha@example.com', name: 'Asha', password: 'secret123');
    final n = await other.restoreBackup(backup);
    expect(n, greaterThan(0));
    expect(other.mySessions.single.rounds.length, s.rounds.length);
    expect(other.profile?.name, 'Asha');
  });
}

String _json(SimSession s) => jsonEncode(s.toJson());
