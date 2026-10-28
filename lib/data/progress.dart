import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../content/catalog.dart';
import '../content/catalog.dart' as cat show concepts, subjects;
import '../content/insights.dart';
import '../engine/registry.dart';
import 'app_store.dart';
import 'coach.dart';
import 'models.dart';

/// How a concept stands for the learner, from their own attempts.
enum MasteryStatus { notStarted, practised, needsWork, secure }

class ConceptProgress {
  const ConceptProgress(this.concept, this.status, this.attempts);
  final Concept concept;
  final MasteryStatus status;
  final int attempts;
}

class Milestone {
  const Milestone(this.title, this.description, this.achieved);
  final String title;
  final String description;
  final bool achieved;
}

class SubjectProgress {
  const SubjectProgress(this.subject, this.completed, this.available);
  final Subject subject;
  final int completed;
  final int available;
}

/// A learner's progress scorecard, computed from their own attempts.
///
/// The progress index measures practice and reflection — breadth, finished
/// debriefs, transfer answers, forecast calibration and reading — not
/// ability. It is never used as a grade.
class ProgressReport {
  ProgressReport._({
    required this.name,
    required this.email,
    required this.generatedAt,
    required this.completed,
    required this.scenariosCompleted,
    required this.scenariosAvailable,
    required this.subjects,
    required this.roundsLocked,
    required this.reflections,
    required this.transferAnswered,
    required this.transferCorrect,
    required this.calibrationEarly,
    required this.calibrationRecent,
    required this.calibrationOverall,
    required this.rubricAverages,
    required this.concepts,
    required this.insightsRead,
    required this.replays,
    required this.alternativeRuns,
    required this.coachDebriefs,
    required this.mockInterviews,
    required this.bestInterviewScore,
  });

  final String name;
  final String email;
  final DateTime generatedAt;
  final List<SimSession> completed;
  final int scenariosCompleted;
  final int scenariosAvailable;
  final List<SubjectProgress> subjects;
  final int roundsLocked;
  final int reflections;
  final int transferAnswered;
  final int transferCorrect;

  /// Forecast accuracy (1 = perfect) over the first and most recent halves
  /// of the learner's locked predictions, and overall.
  final double? calibrationEarly;
  final double? calibrationRecent;
  final double? calibrationOverall;

  /// Faculty rubric levels (1–4) averaged over released reviews.
  final Map<String, double> rubricAverages;
  final List<ConceptProgress> concepts;
  final int insightsRead;
  final int replays;
  final int alternativeRuns;

  /// Coach debriefs with at least one answer, and mock interviews that
  /// were scored.
  final int coachDebriefs;
  final int mockInterviews;
  final int? bestInterviewScore;

  int get subjectsPractised => subjects.where((s) => s.completed > 0).length;
  int get subjectsAvailable => subjects.length;
  double? get transferAccuracy =>
      transferAnswered == 0 ? null : transferCorrect / transferAnswered;

  static const weights = {
    'Breadth (scenarios completed)': 0.30,
    'Reflection (post-round notes)': 0.20,
    'Transfer questions answered correctly': 0.20,
    'Forecast calibration': 0.15,
    'Insights read': 0.15,
  };

  Map<String, double> get components => {
        'Breadth (scenarios completed)':
            scenariosAvailable == 0 ? 0 : scenariosCompleted / scenariosAvailable,
        'Reflection (post-round notes)':
            roundsLocked == 0 ? 0 : reflections / roundsLocked,
        'Transfer questions answered correctly': transferAccuracy ?? 0,
        'Forecast calibration': calibrationOverall ?? 0,
        'Insights read': insightPosts.isEmpty
            ? 0
            : (insightsRead / insightPosts.length).clamp(0, 1).toDouble(),
      };

  /// 0–100 progress index (weighted average of [components]).
  int get index => (components.entries
              .fold<double>(0, (a, e) => a + e.value * weights[e.key]!) *
          100)
      .round();

  String get level => switch (index) {
        < 25 => 'Getting started',
        < 50 => 'Building',
        < 75 => 'Consistent',
        _ => 'Advanced practitioner',
      };

  List<Milestone> get milestones => [
        Milestone('First simulation', 'Complete any simulation with a '
            'debrief.', completed.isNotEmpty),
        Milestone('Three subjects', 'Complete simulations in three '
            'subjects.', subjectsPractised >= 3),
        Milestone('Run the company', 'Complete the ERP simulation.',
            completed.any((s) => s.scenarioId == 'run-the-company')),
        Milestone('Stress-tested', 'Replay a simulation under alternative '
            'conditions.', alternativeRuns > 0),
        Milestone('Transfer', 'Answer three transfer questions correctly.',
            transferCorrect >= 3),
        Milestone('Calibrated', 'Reach 85% forecast accuracy over at least '
            'ten predictions.',
            (calibrationOverall ?? 0) >= 0.85 && roundsLocked >= 10),
        Milestone('Interview-ready reader', 'Read ten Insights posts.',
            insightsRead >= 10),
        Milestone('Mock interview', 'Finish a mock case interview with the '
            'coach and get feedback.', mockInterviews > 0),
        Milestone('All-rounder', 'Complete every available simulation.',
            scenariosAvailable > 0 && scenariosCompleted == scenariosAvailable),
      ];

  /// A fingerprint of the attempts in this report. Anyone holding the
  /// learner's backup file can recompute it in the app.
  String get verificationCode => codeFor(email, completed);

  static String codeFor(String email, Iterable<SimSession> completed) {
    final parts = completed
        .map((s) => '${s.id}|${s.scenarioId}|${s.scenarioVersion}|'
            '${s.completedAt?.toUtc().toIso8601String()}|${s.rounds.length}')
        .toList()
      ..sort();
    final digest = sha256
        .convert(utf8.encode('${email.toLowerCase()}\n${parts.join('\n')}'))
        .toString()
        .toUpperCase();
    return 'MPL-${digest.substring(0, 4)}-${digest.substring(4, 8)}-'
        '${digest.substring(8, 12)}';
  }

  static double _accuracy(double predicted, double actual) {
    final denom = [predicted.abs(), actual.abs(), 1.0]
        .reduce((a, b) => a > b ? a : b);
    final err = ((predicted - actual).abs() / denom).clamp(0.0, 1.0);
    return 1 - err;
  }

  static double? _mean(List<double> xs) =>
      xs.isEmpty ? null : xs.reduce((a, b) => a + b) / xs.length;

  factory ProgressReport.of(AppStore store) {
    final mine = store.mySessions;
    final completed = mine
        .where((s) => s.status == SessionStatus.completed)
        .toList()
      ..sort((a, b) => (a.completedAt ?? a.updatedAt)
          .compareTo(b.completedAt ?? b.updatedAt));
    final available =
        scenarios.where((s) => engines.containsKey(s.id)).toList();
    final doneIds = completed.map((s) => s.scenarioId).toSet();

    final subjectRows = <SubjectProgress>[
      for (final sub in cat.subjects)
        if (available.any((x) => x.subjectId == sub.id))
          SubjectProgress(
            sub,
            available
                .where((x) => x.subjectId == sub.id && doneIds.contains(x.id))
                .length,
            available.where((x) => x.subjectId == sub.id).length,
          ),
    ];

    final rounds = [
      for (final s in mine)
        for (final r in s.rounds) (s, r)
    ]..sort((a, b) => a.$2.submittedAt.compareTo(b.$2.submittedAt));
    final accuracies = <double>[];
    for (final (s, r) in rounds) {
      final p = r.journal.predictedValue;
      final metric = engineFor(s.scenarioId).predictionMetric;
      final actual = r.result.metrics[metric];
      if (p != null && actual != null) accuracies.add(_accuracy(p, actual));
    }
    final half = accuracies.length ~/ 2;

    var tAnswered = 0, tCorrect = 0;
    for (final s in completed) {
      final c = s.debrief.transferChoice;
      if (c == null) continue;
      tAnswered++;
      if (c == engineFor(s.scenarioId).transfer.correctIndex) tCorrect++;
    }

    final rubricSums = <String, List<int>>{};
    for (final s in completed) {
      final r = store.releasedReview(s.id);
      if (r == null) continue;
      r.scores.forEach((k, v) => (rubricSums[k] ??= []).add(v));
    }

    final weak = {for (final w in store.weakConcepts()) w.conceptId};
    final conceptRows = <ConceptProgress>[];
    for (final c in cat.concepts) {
      final attempts = completed
          .where((s) => scenarioById(s.scenarioId).conceptIds.contains(c.id))
          .length;
      final touched = mine.any(
          (s) => scenarioById(s.scenarioId).conceptIds.contains(c.id));
      final status = weak.contains(c.id)
          ? MasteryStatus.needsWork
          : attempts >= 1
              ? MasteryStatus.secure
              : touched
                  ? MasteryStatus.practised
                  : MasteryStatus.notStarted;
      if (status != MasteryStatus.notStarted || c.scenarioIds.isNotEmpty) {
        conceptRows.add(ConceptProgress(c, status, attempts));
      }
    }

    final coach = store.myCoachThreads;
    final scored = [
      for (final t in coach)
        if (t.mode == CoachMode.interview && t.feedback != null)
          t.feedback!.overall
    ];

    return ProgressReport._(
      name: store.profile?.name ?? store.account?.name ?? '',
      email: store.account?.email ?? '',
      generatedAt: DateTime.now(),
      completed: completed,
      scenariosCompleted: doneIds.length,
      scenariosAvailable: available.length,
      subjects: subjectRows,
      roundsLocked: rounds.length,
      reflections: rounds.where((x) => x.$2.post != null).length,
      transferAnswered: tAnswered,
      transferCorrect: tCorrect,
      calibrationEarly:
          accuracies.length < 4 ? null : _mean(accuracies.sublist(0, half)),
      calibrationRecent:
          accuracies.length < 4 ? null : _mean(accuracies.sublist(half)),
      calibrationOverall: _mean(accuracies),
      rubricAverages: rubricSums.map((k, v) =>
          MapEntry(k, v.reduce((a, b) => a + b) / v.length)),
      concepts: conceptRows,
      insightsRead: store.readPosts.length,
      replays: mine.where((s) => s.replayOfId != null).length,
      alternativeRuns: completed.where((s) => s.conditions == 'alternative')
          .length,
      coachDebriefs: coach
          .where((t) => t.mode == CoachMode.debrief && t.studentTurns > 0)
          .length,
      mockInterviews: scored.length,
      bestInterviewScore:
          scored.isEmpty ? null : scored.reduce((a, b) => a > b ? a : b),
    );
  }

  /// Recomputes the verification code from a backup file's contents.
  static (String code, int attempts, String email)? verifyBackup(String raw) {
    try {
      final j = (jsonDecode(raw) as Map).cast<String, dynamic>();
      if (j['format'] != 'mba-practice-lab-backup') return null;
      final email =
          ((j['account'] as Map?)?['email'] as String?) ?? '';
      final sessions = (j['sessions'] as List)
          .map((e) => SimSession.fromJson((e as Map).cast()))
          .where((s) => s.status == SessionStatus.completed)
          .toList();
      return (codeFor(email, sessions), sessions.length, email);
    } catch (_) {
      return null;
    }
  }
}
