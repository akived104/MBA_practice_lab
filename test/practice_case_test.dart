import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mba_practice_lab/data/practice_case.dart';
import 'package:mba_practice_lab/data/practice_coach.dart';
import 'package:mba_practice_lab/engine/pricing_engine.dart';
import 'package:mba_practice_lab/engine/registry.dart';
import 'package:mba_practice_lab/engine/working_capital_engine.dart';
import 'package:mba_practice_lab/ui/agent_snapshot.dart';
import 'package:mba_practice_lab/ui/coach_case.dart';
import 'package:mba_practice_lab/data/coach.dart';
import 'package:mba_practice_lab/ui/screens/practice_coach_screen.dart';
import 'package:mba_practice_lab/ui/voice.dart';

import 'practice_coach_test.dart' show host, storeWithAttempt;

PracticeCase sampleCase({CaseDifficulty d = CaseDifficulty.hardest}) =>
    PracticeCase(
      id: 'case_1',
      scenarioId: PricingEngine.id,
      title: 'Tavo: price war',
      company: 'Tavo Appliances',
      market: 'Online sales in metro cities',
      setting: 'A cheaper rival is taking share.',
      twist: 'Thinner margins.',
      difficulty: d,
      createdAt: DateTime(2026, 12, 20),
    );

void main() {
  voiceTests();
  test('a case swaps the engine company name in briefs and messages', () {
    final c = sampleCase();
    final engine = engineFor(PricingEngine.id);
    final s = engine.initialState('standard', 3);
    for (var r = 1; r <= engine.roundCount; r++) {
      final b = caseBrief(c, PricingEngine.id, engine.roundBrief(s, r, 'standard'));
      final all = [
        b.title,
        b.situation,
        ...b.headlines,
        for (final m in b.messages) '${m.subject} ${m.text}',
        for (final e in b.evidence) '${e.title} ${e.body}',
      ].join(' ');
      expect(all, isNot(contains('Ember')));
    }
    expect(caseText(c, PricingEngine.id, 'Your brand, Ember, sells kettles.'),
        'Your brand, Tavo Appliances, sells kettles.');
    expect(caseText(null, PricingEngine.id, 'Ember'), 'Ember');
  });

  test('difficulty sets conditions and the round time limit', () {
    expect(CaseDifficulty.standard.conditions, 'standard');
    expect(CaseDifficulty.harder.conditions, 'alternative');
    expect(CaseDifficulty.harder.roundTimeLimitMinutes, isNull);
    expect(CaseDifficulty.hardest.roundTimeLimitMinutes, hardestRoundMinutes);
  });

  test('a case survives JSON and an agent action round trip', () {
    final c = sampleCase();
    final back = PracticeCase.fromJson(jsonDecode(jsonEncode(c.toJson())));
    expect(back.company, c.company);
    expect(back.difficulty, CaseDifficulty.hardest);
    final action = AgentAction.fromJson({
      'type': 'practice_case',
      'scenarioId': PricingEngine.id,
      'title': 'T',
      'company': 'Tavo',
      'market': 'M',
      'setting': 'S',
      'twist': 'W',
      'difficulty': 'harder',
      'conceptId': null,
      'reason': 'R',
    });
    final again = AgentAction.fromJson(action.toJson());
    expect(again.caseData['company'], 'Tavo');
    expect(again.note, contains('practice case'));
    final pc = PracticeCase.fromAction(again.caseData,
        id: 'x', at: DateTime(2026), ai: true);
    expect(pc.difficulty, CaseDifficulty.harder);
    expect(pc.conceptId, isNull);
  });

  test('starting a case plays the engine with the case settings', () async {
    final store = await storeWithAttempt();
    final s = await store.startPracticeCase(sampleCase());
    expect(s.caseId, 'case_1');
    expect(s.conditions, 'alternative');
    expect(s.roundTimeLimitMinutes, hardestRoundMinutes);
    expect(store.practiceCoach.cases.single.id, 'case_1');
    expect(store.briefFor(s, s.initialState, 1).situation,
        isNot(contains('Ember')));
    // The coach's record of the attempt names the case.
    final record =
        coachCaseFor(s, practiceCase: store.practiceCase(s.caseId)).record;
    expect(record, contains('## Practice case'));
    expect(record, contains('Tavo Appliances'));
    final snap = jsonDecode(jsonEncode(learnerSnapshot(store))) as Map;
    expect((snap['cases'] as List).single['attempts'], 1);
    // A replay keeps the case.
    final again = await store.startReplay(s, sameConditions: true);
    expect(again.caseId, 'case_1');
  });

  test('offline coach writes a case for a finished simulation and raises '
      'the difficulty', () async {
    final store = await storeWithAttempt();
    const coach = OfflinePracticeCoach();
    final reply = await coach.respond(learnerSnapshot(store),
        [AgentTurn('student', 'Give me a new practice case', DateTime.now())]);
    final a = reply.actions.single;
    expect(a.type, 'practice_case');
    expect(a.caseData['scenarioId'], WorkingCapitalEngine.id);
    expect(a.caseData['difficulty'], 'harder');
    final first = PracticeCase.fromAction(a.caseData,
        id: 'c1', at: DateTime.now(), ai: false);
    await store.savePracticeCase(first);
    final next = await coach.respond(learnerSnapshot(store),
        [AgentTurn('student', 'another case please', DateTime.now())]);
    expect(next.actions.single.caseData['difficulty'], 'hardest');
    expect(next.actions.single.caseData['company'],
        isNot(first.company), reason: 'a different setting each time');
  });

  testWidgets('a case card in the coach starts the attempt', (tester) async {
    final store = await storeWithAttempt();
    await tester.binding.setSurfaceSize(const Size(900, 1600));
    await tester.pumpWidget(host(store,
        const PracticeCoachScreen(initialMessage: 'Give me a new practice case')));
    await tester.pumpAndSettle();
    expect(find.text('Start this case'), findsOneWidget);
    await tester.tap(find.text('Save for later'));
    await tester.pumpAndSettle();
    expect(find.text('Your practice cases'), findsOneWidget);
    expect(store.practiceCoach.cases, hasLength(1));
    await tester.tap(find.text('Start this case'));
    await tester.pumpAndSettle();
    expect(store.sessions.where((s) => s.caseId != null), hasLength(1));
    await tester.binding.setSurfaceSize(null);
  });
}

class _FakeVoice implements VoiceIO {
  bool _on = false;
  @override
  Future<bool> init() async => true;
  @override
  Future<void> listen(void Function(String words, bool done) onWords) async {
    _on = true;
    onWords('Drill me on working capital', false);
  }

  @override
  Future<SpokenAnswer?> stop() async {
    _on = false;
    return null;
  }

  @override
  bool get listening => _on;
  @override
  Future<void> speak(String text, {String? speaker}) async {}
  @override
  Future<void> silence() async {}
}

void voiceTests() {
  testWidgets('the Coach tab mic puts speech in the message box',
      (tester) async {
    final store = await storeWithAttempt();
    final old = voiceFactory;
    voiceFactory = _FakeVoice.new;
    addTearDown(() => voiceFactory = old);
    await tester.binding.setSurfaceSize(const Size(900, 1600));
    await tester.pumpWidget(host(store, const PracticeCoachScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Speak your answer'));
    await tester.pumpAndSettle();
    expect(find.text('Drill me on working capital'), findsOneWidget);
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(store.practiceCoach.turns.where((t) => !t.fromCoach).last.text,
        'Drill me on working capital');
    await tester.binding.setSurfaceSize(null);
  });
}
