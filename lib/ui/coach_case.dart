import '../content/catalog.dart';
import '../data/coach.dart';
import '../data/models.dart';
import '../data/practice_case.dart';
import '../engine/registry.dart';
import 'widgets/common.dart';
import 'widgets/session_views.dart';

String _clip(String s, int n) {
  final t = s.trim().replaceAll(RegExp(r'\s+'), ' ');
  return t.length <= n ? t : '${t.substring(0, n - 1)}…';
}

/// Builds what the coach knows about an attempt: the written case record
/// for the AI coach, and case-specific scripted prompts for the offline one.
CoachCase coachCaseFor(SimSession s, {PracticeCase? practiceCase}) {
  final pcase = practiceCase;
  final info = scenarioById(s.scenarioId);
  final engine = engineFor(s.scenarioId);
  final unit = engine.roundUnit;
  final predicted =
      engine.metrics.firstWhere((m) => m.key == engine.predictionMetric);
  final opening = engine.openingMetrics(s.initialState);
  final heads = headlineMetrics(s.scenarioId);
  final concepts = [
    for (final id in info.conceptIds)
      if (conceptById(id) != null) conceptById(id)!
  ];

  // ------------------------------------------------------ full case record
  final b = StringBuffer(caseText(pcase, s.scenarioId, sessionReport(s)));
  b.writeln();
  if (pcase != null) {
    b.writeln('## Practice case');
    b.writeln('This attempt plays a practice case the coach wrote on top of '
        'the simulation (${pcase.difficulty.label} difficulty): '
        '${pcase.brief}');
    b.writeln();
  }
  b.writeln('## Model assumptions');
  for (final a in engine.assumptions) {
    b.writeln('- $a');
  }
  b.writeln();
  b.writeln('## Starting position');
  for (final m in heads) {
    b.writeln('- ${m.label}: ${formatMetric(m.format, opening[m.key] ?? 0)}');
  }
  b.writeln();
  b.writeln('## Round detail');
  for (final r in s.rounds) {
    final before =
        r.round == 1 ? s.initialState : s.rounds[r.round - 2].result.state;
    final brief = caseBrief(
        pcase, s.scenarioId, engine.roundBrief(before, r.round, s.conditions));
    b.writeln('### $unit ${r.round}: ${brief.title}');
    b.writeln('Situation: ${_clip(brief.situation, 600)}');
    b.writeln('What the round tested: ${brief.tests}');
    for (final m in brief.messages) {
      b.writeln('Message from ${m.from} (${m.role}): ${_clip(m.text, 300)}');
    }
    b.writeln('Results: ${[
      for (final m in engine.metrics)
        if (r.result.metrics[m.key] != null)
          '${m.label} ${formatMetric(m.format, r.result.metrics[m.key]!)}'
    ].join('; ')}');
    b.writeln('Predicted ${predicted.label.toLowerCase()}: '
        '${r.journal.predictedValue == null ? 'no prediction' : formatMetric(predicted.format, r.journal.predictedValue!)} '
        '(confidence ${r.journal.confidence}/5)');
    if (r.journal.expectation.trim().isNotEmpty) {
      b.writeln('Expected: ${r.journal.expectation.trim()}');
    }
    for (final f in r.result.outcome) {
      b.writeln('Outcome note: ${f.text}');
    }
    b.writeln();
  }
  if (s.debrief.reflections.isNotEmpty) {
    b.writeln('## Debrief answers so far');
    s.debrief.reflections.forEach((i, v) {
      if (v.trim().isNotEmpty && i < engine.debriefQuestions.length) {
        b.writeln('Q: ${engine.debriefQuestions[i]}');
        b.writeln('A: ${v.trim()}');
      }
    });
    b.writeln();
  }
  if (s.debrief.transferChoice != null) {
    b.writeln('## Transfer question');
    b.writeln('${engine.transfer.situation} ${engine.transfer.question}');
    b.writeln('Student chose: '
        '${engine.transfer.options[s.debrief.transferChoice!]}');
    b.writeln('Model answer: '
        '${engine.transfer.options[engine.transfer.correctIndex]}. '
        '${engine.transfer.explanation}');
    b.writeln();
  }
  if (concepts.isNotEmpty) {
    b.writeln('## Concepts this simulation teaches');
    for (final c in concepts) {
      b.writeln('- ${c.name}: ${c.summary}');
    }
  }

  // ---------------------------------------------------- offline scripts
  RoundRecord? worst;
  var worstGap = 0.0;
  for (final r in s.rounds) {
    final p = r.journal.predictedValue;
    final a = r.result.metrics[engine.predictionMetric];
    if (p == null || a == null) continue;
    final gap = (p - a).abs() / [a.abs(), p.abs(), 1.0].reduce((x, y) => x > y ? x : y);
    if (gap > worstGap) {
      worstGap = gap;
      worst = r;
    }
  }
  final finals = finalMetrics(s);
  final firstHead = heads.isEmpty ? null : heads.first;
  final String debriefOpening;
  if (worst != null && worstGap > 0.05) {
    debriefOpening = "Let's debrief ${info.title}. Your biggest forecasting "
        'gap was in $unit ${worst.round}: you predicted '
        '${formatMetric(predicted.format, worst.journal.predictedValue!)} for '
        '${predicted.label.toLowerCase()}, and the result was '
        '${formatMetric(predicted.format, worst.result.metrics[engine.predictionMetric]!)}.'
        '\n\nWhat do you think drove the difference?';
  } else if (firstHead != null) {
    debriefOpening = "Let's debrief ${info.title}. ${firstHead.label} moved "
        'from ${formatMetric(firstHead.format, opening[firstHead.key] ?? 0)} '
        'to ${formatMetric(firstHead.format, finals[firstHead.key] ?? 0)}.'
        '\n\nWhich single decision mattered most for that result, and why?';
  } else {
    debriefOpening = "Let's debrief ${info.title}. Which single decision "
        'mattered most for how things turned out, and why?';
  }
  final assumption = s.plan.assumptions.trim();
  final debriefQuestions = [
    assumption.isEmpty
        ? 'Which of your assumptions held up worst, and when did you notice?'
        : 'Your plan assumed: "${_clip(assumption, 160)}". Which part of '
            'that held up worst, and when did you notice?',
    ...engine.debriefQuestions.take(2),
    if (concepts.isNotEmpty)
      'Explain ${concepts.first.name.toLowerCase()} in two sentences, as you '
          'would to an interviewer, using a number from this case.',
    'With the same information you had at the start, what would you do '
        'differently in $unit 1?',
  ];

  final startFacts = [
    for (final m in heads.take(3))
      '${m.label.toLowerCase()} is ${formatMetric(m.format, opening[m.key] ?? 0)}'
  ].join(', ');
  String twist = 'demand has just turned out 15% lower than planned';
  if (s.rounds.length >= 2) {
    final brief = caseBrief(pcase, s.scenarioId,
        engine.roundBrief(s.rounds[0].result.state, 2, s.conditions));
    final urgent = brief.messages.where((m) => m.urgent);
    twist = urgent.isNotEmpty
        ? '${urgent.first.from} (${urgent.first.role}) says: '
            '"${_clip(urgent.first.text, 220)}"'
        : brief.headlines.isNotEmpty
            ? brief.headlines.first
            : _clip(brief.situation, 220);
  }
  final interviewOpening = "Thanks for coming in. Let's start with a case."
      '\n\n${_clip(pcase == null ? info.context : '${caseText(pcase, s.scenarioId, info.context)} ${pcase.setting}', 700)}\n\n'
      'The client has asked for our help: '
      '${info.objectives.isEmpty ? 'what should they do?' : info.objectives.first.toLowerCase()}'
      '\n\nHow would you approach this problem?';
  final interviewQuestions = [
    'Good. What are the two or three questions you would most want answered '
        'first, and why those?',
    "Let's look at some numbers. ${startFacts.isEmpty ? 'Assume the business is profitable but short of cash.' : 'Right now, $startFacts.'} "
        'Which figure concerns you most, and what would you calculate first?',
    'Here is some new information: $twist. How does that change your '
        'thinking?',
    'What are the main risks in your approach, and how would you limit '
        'them?',
    'The CEO walks in. Give me your recommendation in under a minute.',
  ];

  final lastHead = heads.length > 1 ? heads[1] : firstHead;
  final boardroomOpening = 'CEO Vikram Desai: Welcome. The board has read '
      'your results on ${info.title}.'
      '${firstHead == null ? '' : ' ${firstHead.label} went from ${formatMetric(firstHead.format, opening[firstHead.key] ?? 0)} to ${formatMetric(firstHead.format, finals[firstHead.key] ?? 0)}.'}'
      ' Let us start with the money.\n\n'
      'CFO Priya Menon: What did your decisions do to cash and margin, and '
      'was that trade-off worth it?';
  final boardroomQuestions = [
    'CMO Arjun Rao: Which customer, pricing or market decision mattered '
        'most for your results, and what did it cost you in another '
        'function?',
    'COO Kavita Shah: ${s.rounds.length >= 2 ? 'When the situation changed in $unit 2 ($twist), ' : 'When conditions changed, '}'
        'how did your operating plan hold up, and what would you change?',
    if (worst != null && worstGap > 0.05)
      'CFO Priya Menon: In $unit ${worst.round} you forecast '
          '${formatMetric(predicted.format, worst.journal.predictedValue!)} '
          'for ${predicted.label.toLowerCase()} and got '
          '${formatMetric(predicted.format, worst.result.metrics[engine.predictionMetric]!)}. '
          'What did you misjudge?'
    else if (lastHead != null)
      'CFO Priya Menon: ${lastHead.label} ended at '
          '${formatMetric(lastHead.format, finals[lastHead.key] ?? 0)}. '
          'Which decision drove that, and would you make it again?',
    'CEO Vikram Desai: What was the biggest risk you took, and how did you '
        'limit it?',
    'CEO Vikram Desai: If the board gave you one more $unit, what would you '
        'do first, and why?',
  ];

  return CoachCase(
    boardroomOpening: boardroomOpening,
    boardroomQuestions: boardroomQuestions,
    title: info.title,
    record: b.toString(),
    debriefOpening: debriefOpening,
    debriefQuestions: debriefQuestions,
    interviewOpening: interviewOpening,
    interviewQuestions: interviewQuestions,
    takeaways: [
      for (final c in concepts.take(3)) '${c.name}: ${c.summary}',
      if (concepts.isEmpty)
        'Name the trade-off, quantify it, and say what you would watch next.',
    ],
  );
}
