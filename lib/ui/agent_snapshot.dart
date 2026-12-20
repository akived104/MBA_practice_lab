import '../content/catalog.dart';
import '../core/format.dart';
import '../data/app_store.dart';
import '../data/coach.dart';
import '../data/models.dart';
import '../data/progress.dart';
import '../engine/registry.dart';
import 'coach_case.dart';
import 'widgets/common.dart';
import 'widgets/session_views.dart';

/// How many attempt records go to the agent in full. Older attempts are
/// listed with a one-line result only.
const _fullRecords = 12;

double _round2(double? v) => v == null ? 0 : (v * 100).round() / 100;

/// The student's data that the practice coach agent can read through its
/// tools. Every number in it is calculated by the app's simulation engines
/// or progress scorecard, so the agent can explain figures without
/// inventing them.
Map<String, dynamic> learnerSnapshot(AppStore store) {
  final report = ProgressReport.of(store);
  final p = store.profile;
  final pc = store.practiceCoach;

  final attempts = [...store.mySessions]
    ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  final doneCount = <String, int>{};
  final triedCount = <String, int>{};
  for (final s in attempts) {
    triedCount[s.scenarioId] = (triedCount[s.scenarioId] ?? 0) + 1;
    if (s.status == SessionStatus.completed) {
      doneCount[s.scenarioId] = (doneCount[s.scenarioId] ?? 0) + 1;
    }
  }

  String resultLine(SimSession s) {
    if (s.rounds.isEmpty) return 'No rounds played yet';
    final engine = engineFor(s.scenarioId);
    final opening = engine.openingMetrics(s.initialState);
    final finals = finalMetrics(s);
    return [
      for (final m in headlineMetrics(s.scenarioId).take(3))
        '${m.label} ${formatMetric(m.format, opening[m.key] ?? 0)} → '
            '${formatMetric(m.format, finals[m.key] ?? 0)}'
    ].join('; ');
  }

  final interviews = [
    for (final t in store.myCoachThreads)
      if (t.feedback != null && t.mode != CoachMode.debrief)
        {
          'type': t.mode == CoachMode.boardroom
              ? 'Boardroom Challenge'
              : 'Mock interview',
          'attemptId': t.sessionId,
          'simulation': store.session(t.sessionId) == null
              ? null
              : scenarioById(store.session(t.sessionId)!.scenarioId).title,
          'date': formatDate(t.updatedAt),
          'overall': t.feedback!.overall,
          if (t.feedback!.decisionQuality != null)
            'decisionQuality': t.feedback!.decisionQuality,
          'scores': {
            for (final sc in t.feedback!.scores) sc.dimension: sc.score
          },
          'automated': t.feedback!.automated,
        }
  ];

  return {
    'profile': {
      'name': p?.name ?? store.account?.name ?? '',
      'programmeStage': p?.programStage ?? '',
      'institution': p?.institution ?? '',
      'subjects': p?.subjects ?? const [],
      'careerInterests': p?.careerInterests ?? const [],
      'goals': p?.goals ?? '',
    },
    'progress': {
      'index': report.index,
      'indexNote': 'Measures practice and reflection, not ability.',
      'components': {
        for (final e in report.components.entries) e.key: _round2(e.value)
      },
      'weights': ProgressReport.weights,
      'scenariosCompleted': report.scenariosCompleted,
      'scenariosAvailable': report.scenariosAvailable,
      'subjects': [
        for (final sp in report.subjects)
          {
            'id': sp.subject.id,
            'name': sp.subject.name,
            'completed': sp.completed,
            'available': sp.available
          }
      ],
      'roundsLocked': report.roundsLocked,
      'roundsWithReflection': report.reflections,
      'transferAnswered': report.transferAnswered,
      'transferCorrect': report.transferCorrect,
      'forecastAccuracyEarly': report.calibrationEarly == null
          ? null
          : _round2(report.calibrationEarly),
      'forecastAccuracyRecent': report.calibrationRecent == null
          ? null
          : _round2(report.calibrationRecent),
      'coachDebriefs': report.coachDebriefs,
      'mockInterviews': report.mockInterviews,
      'bestInterviewScore': report.bestInterviewScore,
      'insightsRead': report.insightsRead,
    },
    'simulations': [
      for (final sc in scenarios)
        if (engines.containsKey(sc.id))
          {
            'id': sc.id,
            'title': sc.title,
            'subject': sc.subjectId,
            'topic': sc.topic,
            'difficulty': sc.difficulty,
            'duration': sc.durationLabel,
            'concepts': sc.conceptIds,
            'completed': doneCount[sc.id] ?? 0,
            'attempts': triedCount[sc.id] ?? 0,
          }
    ],
    'attempts': [
      for (final (i, s) in attempts.indexed)
        {
          'id': s.id,
          'scenarioId': s.scenarioId,
          'title': scenarioById(s.scenarioId).title,
          'status': s.status.name,
          'date': formatDate(s.updatedAt),
          'rounds': s.rounds.length,
          'conditions': s.conditions,
          'result': resultLine(s),
          if (store.practiceCase(s.caseId) != null)
            'case': store.practiceCase(s.caseId)!.title,
          if (i < _fullRecords && s.rounds.isNotEmpty)
            'record': coachCaseFor(s,
                    practiceCase: store.practiceCase(s.caseId))
                .record,
        }
    ],
    'concepts': [
      for (final c in report.concepts)
        {
          'id': c.concept.id,
          'name': c.concept.name,
          'subject': c.concept.subjectId,
          'status': c.status.name,
          'attempts': c.attempts,
        }
    ],
    'weakConcepts': [
      for (final w in store.weakConcepts())
        {
          'id': w.conceptId,
          'name': conceptById(w.conceptId)?.name ?? w.conceptId,
          'evidence': w.evidence,
        }
    ],
    'drills': [
      for (final d in pc.drills.reversed.take(30))
        {
          'conceptId': d.conceptId,
          'question': d.question,
          'score': d.score,
          'date': formatDate(d.at),
        }
    ],
    'cases': [
      for (final c in pc.cases.reversed.take(20))
        {
          'id': c.id,
          'scenarioId': c.scenarioId,
          'title': c.title,
          'company': c.company,
          'difficulty': c.difficulty.name,
          'created': formatDate(c.createdAt),
          'attempts': attempts.where((s) => s.caseId == c.id).length,
          'finished': attempts
              .where((s) =>
                  s.caseId == c.id && s.status == SessionStatus.completed)
              .length,
        }
    ],
    'interviews': interviews,
    'plan': pc.plan == null
        ? null
        : {
            'title': pc.plan!.title,
            'savedOn': formatDate(pc.plan!.savedAt),
            'steps': [
              for (final (i, st) in pc.plan!.steps.indexed)
                {...st.toJson(), 'done': pc.plan!.done.contains(i)}
            ],
          },
  };
}
