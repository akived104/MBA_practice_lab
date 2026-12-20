import '../engine/engine.dart';

String newId(String prefix) {
  final t = DateTime.now().microsecondsSinceEpoch;
  _counter = (_counter + 1) % 100000;
  return '$prefix-${t.toRadixString(36)}${_counter.toRadixString(36)}';
}

int _counter = 0;

DateTime? _date(dynamic v) => v == null ? null : DateTime.parse(v as String);
List<String> _strings(dynamic v) => (v as List? ?? const []).cast<String>();
Map<String, dynamic> _map(dynamic v) =>
    (v as Map? ?? const {}).cast<String, dynamic>();

enum UserRole { student, faculty }

class AccessibilityPrefs {
  const AccessibilityPrefs({
    this.textScale = 1.0,
    this.highContrast = false,
    this.reduceMotion = false,
    this.themeMode = 'system',
    this.preferTables = false,
  });
  final double textScale;
  final bool highContrast;
  final bool reduceMotion;
  final String themeMode; // system | light | dark

  /// Show data tables instead of charts by default.
  final bool preferTables;

  AccessibilityPrefs copyWith({
    double? textScale,
    bool? highContrast,
    bool? reduceMotion,
    String? themeMode,
    bool? preferTables,
  }) =>
      AccessibilityPrefs(
        textScale: textScale ?? this.textScale,
        highContrast: highContrast ?? this.highContrast,
        reduceMotion: reduceMotion ?? this.reduceMotion,
        themeMode: themeMode ?? this.themeMode,
        preferTables: preferTables ?? this.preferTables,
      );

  Map<String, dynamic> toJson() => {
        'textScale': textScale,
        'highContrast': highContrast,
        'reduceMotion': reduceMotion,
        'themeMode': themeMode,
        'preferTables': preferTables,
      };

  factory AccessibilityPrefs.fromJson(Map<String, dynamic> j) =>
      AccessibilityPrefs(
        textScale: (j['textScale'] as num?)?.toDouble() ?? 1.0,
        highContrast: j['highContrast'] as bool? ?? false,
        reduceMotion: j['reduceMotion'] as bool? ?? false,
        themeMode: j['themeMode'] as String? ?? 'system',
        preferTables: j['preferTables'] as bool? ?? false,
      );
}

class DiagnosticResult {
  const DiagnosticResult(this.subjectId, this.answers, this.takenAt);
  final String subjectId;

  /// Question index → selected option.
  final Map<int, int> answers;
  final DateTime takenAt;

  Map<String, dynamic> toJson() => {
        'subjectId': subjectId,
        'answers': answers.map((k, v) => MapEntry('$k', v)),
        'takenAt': takenAt.toIso8601String(),
      };

  factory DiagnosticResult.fromJson(Map<String, dynamic> j) =>
      DiagnosticResult(
        j['subjectId'] as String,
        _map(j['answers']).map((k, v) => MapEntry(int.parse(k), v as int)),
        DateTime.parse(j['takenAt'] as String),
      );
}

class UserProfile {
  const UserProfile({
    required this.name,
    this.role = UserRole.student,
    this.institution = '',
    this.programStage = '',
    this.subjects = const [],
    this.careerInterests = const [],
    this.goals = '',
    this.accessibility = const AccessibilityPrefs(),
    this.diagnostics = const {},
    required this.createdAt,
  });

  final String name;
  final UserRole role;
  final String institution;
  final String programStage;
  final List<String> subjects;
  final List<String> careerInterests;
  final String goals;
  final AccessibilityPrefs accessibility;
  final Map<String, DiagnosticResult> diagnostics;
  final DateTime createdAt;

  UserProfile copyWith({
    String? name,
    UserRole? role,
    String? institution,
    String? programStage,
    List<String>? subjects,
    List<String>? careerInterests,
    String? goals,
    AccessibilityPrefs? accessibility,
    Map<String, DiagnosticResult>? diagnostics,
  }) =>
      UserProfile(
        name: name ?? this.name,
        role: role ?? this.role,
        institution: institution ?? this.institution,
        programStage: programStage ?? this.programStage,
        subjects: subjects ?? this.subjects,
        careerInterests: careerInterests ?? this.careerInterests,
        goals: goals ?? this.goals,
        accessibility: accessibility ?? this.accessibility,
        diagnostics: diagnostics ?? this.diagnostics,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'role': role.name,
        'institution': institution,
        'programStage': programStage,
        'subjects': subjects,
        'careerInterests': careerInterests,
        'goals': goals,
        'accessibility': accessibility.toJson(),
        'diagnostics': diagnostics.map((k, v) => MapEntry(k, v.toJson())),
        'createdAt': createdAt.toIso8601String(),
      };

  factory UserProfile.fromJson(Map<String, dynamic> j) => UserProfile(
        name: j['name'] as String? ?? '',
        role: UserRole.values.byName(j['role'] as String? ?? 'student'),
        institution: j['institution'] as String? ?? '',
        programStage: j['programStage'] as String? ?? '',
        subjects: _strings(j['subjects']),
        careerInterests: _strings(j['careerInterests']),
        goals: j['goals'] as String? ?? '',
        accessibility: AccessibilityPrefs.fromJson(_map(j['accessibility'])),
        diagnostics: _map(j['diagnostics']).map((k, v) =>
            MapEntry(k, DiagnosticResult.fromJson((v as Map).cast()))),
        createdAt: DateTime.parse(j['createdAt'] as String),
      );
}

/// Pre-round decision journal (Module E).
class JournalEntry {
  const JournalEntry({
    this.objective = '',
    this.informationUsed = const [],
    this.informationNote = '',
    this.assumptions = '',
    this.rejectedAlternative = '',
    this.expectation = '',
    this.predictedValue,
    this.confidence = 3,
  });

  final String objective;

  /// Evidence document ids the student marked as influential.
  final List<String> informationUsed;
  final String informationNote;
  final String assumptions;
  final String rejectedAlternative;
  final String expectation;

  /// Numeric prediction of the engine's prediction metric.
  final double? predictedValue;

  /// 1 (not confident) to 5 (very confident).
  final int confidence;

  bool get isComplete =>
      objective.trim().isNotEmpty &&
      assumptions.trim().isNotEmpty &&
      rejectedAlternative.trim().isNotEmpty &&
      expectation.trim().isNotEmpty &&
      predictedValue != null &&
      (informationUsed.isNotEmpty || informationNote.trim().isNotEmpty);

  List<String> missingFields() => [
        if (objective.trim().isEmpty) 'objective',
        if (informationUsed.isEmpty && informationNote.trim().isEmpty)
          'information used',
        if (assumptions.trim().isEmpty) 'assumptions',
        if (rejectedAlternative.trim().isEmpty) 'rejected alternative',
        if (expectation.trim().isEmpty) 'expected outcome',
        if (predictedValue == null) 'numeric prediction (question 6)',
      ];

  JournalEntry copyWith({
    String? objective,
    List<String>? informationUsed,
    String? informationNote,
    String? assumptions,
    String? rejectedAlternative,
    String? expectation,
    double? predictedValue,
    bool clearPrediction = false,
    int? confidence,
  }) =>
      JournalEntry(
        objective: objective ?? this.objective,
        informationUsed: informationUsed ?? this.informationUsed,
        informationNote: informationNote ?? this.informationNote,
        assumptions: assumptions ?? this.assumptions,
        rejectedAlternative: rejectedAlternative ?? this.rejectedAlternative,
        expectation: expectation ?? this.expectation,
        predictedValue:
            clearPrediction ? null : (predictedValue ?? this.predictedValue),
        confidence: confidence ?? this.confidence,
      );

  Map<String, dynamic> toJson() => {
        'objective': objective,
        'informationUsed': informationUsed,
        'informationNote': informationNote,
        'assumptions': assumptions,
        'rejectedAlternative': rejectedAlternative,
        'expectation': expectation,
        'predictedValue': predictedValue,
        'confidence': confidence,
      };

  factory JournalEntry.fromJson(Map<String, dynamic> j) => JournalEntry(
        objective: j['objective'] as String? ?? '',
        informationUsed: _strings(j['informationUsed']),
        informationNote: j['informationNote'] as String? ?? '',
        assumptions: j['assumptions'] as String? ?? '',
        rejectedAlternative: j['rejectedAlternative'] as String? ?? '',
        expectation: j['expectation'] as String? ?? '',
        predictedValue: (j['predictedValue'] as num?)?.toDouble(),
        confidence: j['confidence'] as int? ?? 3,
      );
}

/// Post-round reflection.
class PostReflection {
  const PostReflection({
    this.assumptionFailed = '',
    this.nextAdjustment = '',
  });
  final String assumptionFailed;
  final String nextAdjustment;

  bool get isComplete =>
      assumptionFailed.trim().isNotEmpty && nextAdjustment.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
        'assumptionFailed': assumptionFailed,
        'nextAdjustment': nextAdjustment,
      };

  factory PostReflection.fromJson(Map<String, dynamic> j) => PostReflection(
        assumptionFailed: j['assumptionFailed'] as String? ?? '',
        nextAdjustment: j['nextAdjustment'] as String? ?? '',
      );
}

class RoundRecord {
  RoundRecord({
    required this.round,
    required this.decisions,
    required this.journal,
    required this.result,
    required this.reasoning,
    this.post,
    required this.submittedAt,
    this.lateSubmission = false,
  });

  final int round;
  final Decisions decisions;
  final JournalEntry journal;
  final RoundResult result;
  final List<FeedbackItem> reasoning;
  PostReflection? post;
  final DateTime submittedAt;
  final bool lateSubmission;

  Map<String, dynamic> toJson() => {
        'round': round,
        'decisions': decisions,
        'journal': journal.toJson(),
        'result': result.toJson(),
        'reasoning': reasoning.map((e) => e.toJson()).toList(),
        'post': post?.toJson(),
        'submittedAt': submittedAt.toIso8601String(),
        'lateSubmission': lateSubmission,
      };

  factory RoundRecord.fromJson(Map<String, dynamic> j) => RoundRecord(
        round: j['round'] as int,
        decisions: _map(j['decisions']),
        journal: JournalEntry.fromJson(_map(j['journal'])),
        result: RoundResult.fromJson(_map(j['result'])),
        reasoning: (j['reasoning'] as List? ?? const [])
            .map((e) => FeedbackItem.fromJson((e as Map).cast()))
            .toList(),
        post: j['post'] == null
            ? null
            : PostReflection.fromJson((j['post'] as Map).cast()),
        submittedAt: DateTime.parse(j['submittedAt'] as String),
        lateSubmission: j['lateSubmission'] as bool? ?? false,
      );
}

class SessionPlan {
  const SessionPlan(
      {this.objective = '', this.assumptions = '', this.strategy = ''});
  final String objective;
  final String assumptions;
  final String strategy;

  bool get isComplete =>
      objective.trim().isNotEmpty &&
      assumptions.trim().isNotEmpty &&
      strategy.trim().isNotEmpty;

  Map<String, dynamic> toJson() =>
      {'objective': objective, 'assumptions': assumptions, 'strategy': strategy};

  factory SessionPlan.fromJson(Map<String, dynamic> j) => SessionPlan(
        objective: j['objective'] as String? ?? '',
        assumptions: j['assumptions'] as String? ?? '',
        strategy: j['strategy'] as String? ?? '',
      );
}

class Debrief {
  const Debrief({
    this.reflections = const {},
    this.memo = '',
    this.transferChoice,
    this.transferAnswer = '',
    this.doDifferently = '',
  });

  /// Debrief question index → answer.
  final Map<int, String> reflections;
  final String memo;
  final int? transferChoice;
  final String transferAnswer;
  final String doDifferently;

  Debrief copyWith({
    Map<int, String>? reflections,
    String? memo,
    int? transferChoice,
    String? transferAnswer,
    String? doDifferently,
  }) =>
      Debrief(
        reflections: reflections ?? this.reflections,
        memo: memo ?? this.memo,
        transferChoice: transferChoice ?? this.transferChoice,
        transferAnswer: transferAnswer ?? this.transferAnswer,
        doDifferently: doDifferently ?? this.doDifferently,
      );

  Map<String, dynamic> toJson() => {
        'reflections': reflections.map((k, v) => MapEntry('$k', v)),
        'memo': memo,
        'transferChoice': transferChoice,
        'transferAnswer': transferAnswer,
        'doDifferently': doDifferently,
      };

  factory Debrief.fromJson(Map<String, dynamic> j) => Debrief(
        reflections: _map(j['reflections'])
            .map((k, v) => MapEntry(int.parse(k), v as String)),
        memo: j['memo'] as String? ?? '',
        transferChoice: j['transferChoice'] as int?,
        transferAnswer: j['transferAnswer'] as String? ?? '',
        doDifferently: j['doDifferently'] as String? ?? '',
      );
}

class EventLog {
  const EventLog(this.at, this.type, [this.detail = '']);
  final DateTime at;
  final String type;
  final String detail;

  Map<String, dynamic> toJson() =>
      {'at': at.toIso8601String(), 'type': type, 'detail': detail};
  factory EventLog.fromJson(Map<String, dynamic> j) => EventLog(
      DateTime.parse(j['at'] as String),
      j['type'] as String,
      j['detail'] as String? ?? '');
}

class FeedbackChallenge {
  const FeedbackChallenge(this.round, this.feedback, this.note, this.at);
  final int round;
  final String feedback;
  final String note;
  final DateTime at;

  Map<String, dynamic> toJson() => {
        'round': round,
        'feedback': feedback,
        'note': note,
        'at': at.toIso8601String()
      };
  factory FeedbackChallenge.fromJson(Map<String, dynamic> j) =>
      FeedbackChallenge(j['round'] as int, j['feedback'] as String,
          j['note'] as String, DateTime.parse(j['at'] as String));
}

enum SessionStatus { preparing, inProgress, debrief, completed }

class SimSession {
  SimSession({
    required this.id,
    required this.scenarioId,
    required this.scenarioVersion,
    required this.conditions,
    required this.seed,
    required this.studentName,
    this.ownerId = '',
    this.assignmentId,
    this.replayOfId,
    this.replayKind,
    this.caseId,
    this.status = SessionStatus.preparing,
    required this.createdAt,
    required this.updatedAt,
    required this.initialState,
    List<RoundRecord>? rounds,
    Decisions? draftDecisions,
    this.draftJournal = const JournalEntry(),
    this.plan = const SessionPlan(),
    this.readinessAnswers = const {},
    List<EventLog>? events,
    this.roundTimeLimitMinutes,
    this.roundStartedAt,
    this.debrief = const Debrief(),
    List<FeedbackChallenge>? challenges,
    this.completedAt,
    this.demo = false,
  })  : rounds = rounds ?? [],
        draftDecisions = draftDecisions ?? {},
        events = events ?? [],
        challenges = challenges ?? [];

  final String id;
  final String scenarioId;
  final String scenarioVersion;
  final String conditions;
  final int seed;
  final String studentName;

  /// Account that owns the attempt ('' for data created before accounts).
  String ownerId;
  final String? assignmentId;
  final String? replayOfId;

  /// 'same' or 'new'.
  final String? replayKind;

  /// The practice case this attempt plays, if the coach wrote one.
  final String? caseId;
  SessionStatus status;
  final DateTime createdAt;
  DateTime updatedAt;
  final SimState initialState;
  final List<RoundRecord> rounds;
  Decisions draftDecisions;
  JournalEntry draftJournal;
  SessionPlan plan;
  Map<int, int> readinessAnswers;
  final List<EventLog> events;
  final int? roundTimeLimitMinutes;
  DateTime? roundStartedAt;
  Debrief debrief;
  final List<FeedbackChallenge> challenges;
  DateTime? completedAt;

  /// Generated sample data for the faculty dashboard.
  final bool demo;

  /// The next round to be played (1-based).
  int get nextRound => rounds.length + 1;

  SimState get currentState =>
      rounds.isEmpty ? initialState : rounds.last.result.state;

  /// Whether the latest round still needs its post-round reflection.
  bool get awaitingReflection =>
      rounds.isNotEmpty && rounds.last.post == null;

  Map<String, dynamic> toJson() => {
        'id': id,
        'scenarioId': scenarioId,
        'scenarioVersion': scenarioVersion,
        'conditions': conditions,
        'seed': seed,
        'studentName': studentName,
        'ownerId': ownerId,
        'assignmentId': assignmentId,
        'replayOfId': replayOfId,
        'replayKind': replayKind,
        if (caseId != null) 'caseId': caseId,
        'status': status.name,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'initialState': initialState,
        'rounds': rounds.map((e) => e.toJson()).toList(),
        'draftDecisions': draftDecisions,
        'draftJournal': draftJournal.toJson(),
        'plan': plan.toJson(),
        'readinessAnswers':
            readinessAnswers.map((k, v) => MapEntry('$k', v)),
        'events': events.map((e) => e.toJson()).toList(),
        'roundTimeLimitMinutes': roundTimeLimitMinutes,
        'roundStartedAt': roundStartedAt?.toIso8601String(),
        'debrief': debrief.toJson(),
        'challenges': challenges.map((e) => e.toJson()).toList(),
        'completedAt': completedAt?.toIso8601String(),
        'demo': demo,
      };

  factory SimSession.fromJson(Map<String, dynamic> j) => SimSession(
        id: j['id'] as String,
        scenarioId: j['scenarioId'] as String,
        scenarioVersion: j['scenarioVersion'] as String,
        conditions: j['conditions'] as String,
        seed: j['seed'] as int,
        studentName: j['studentName'] as String? ?? '',
        ownerId: j['ownerId'] as String? ?? '',
        assignmentId: j['assignmentId'] as String?,
        replayOfId: j['replayOfId'] as String?,
        replayKind: j['replayKind'] as String?,
        caseId: j['caseId'] as String?,
        status: SessionStatus.values.byName(j['status'] as String),
        createdAt: DateTime.parse(j['createdAt'] as String),
        updatedAt: DateTime.parse(j['updatedAt'] as String),
        initialState: _map(j['initialState']),
        rounds: (j['rounds'] as List? ?? const [])
            .map((e) => RoundRecord.fromJson((e as Map).cast()))
            .toList(),
        draftDecisions: _map(j['draftDecisions']),
        draftJournal: JournalEntry.fromJson(_map(j['draftJournal'])),
        plan: SessionPlan.fromJson(_map(j['plan'])),
        readinessAnswers: _map(j['readinessAnswers'])
            .map((k, v) => MapEntry(int.parse(k), v as int)),
        events: (j['events'] as List? ?? const [])
            .map((e) => EventLog.fromJson((e as Map).cast()))
            .toList(),
        roundTimeLimitMinutes: j['roundTimeLimitMinutes'] as int?,
        roundStartedAt: _date(j['roundStartedAt']),
        debrief: Debrief.fromJson(_map(j['debrief'])),
        challenges: (j['challenges'] as List? ?? const [])
            .map((e) => FeedbackChallenge.fromJson((e as Map).cast()))
            .toList(),
        completedAt: _date(j['completedAt']),
        demo: j['demo'] as bool? ?? false,
      );
}

class Team {
  const Team({required this.id, required this.name, this.members = const {}});
  final String id;
  final String name;

  /// Member name → role (e.g. "Finance lead").
  final Map<String, String> members;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'members': members};
  factory Team.fromJson(Map<String, dynamic> j) => Team(
        id: j['id'] as String,
        name: j['name'] as String,
        members: _map(j['members']).cast<String, String>(),
      );
}

class Course {
  Course({
    required this.id,
    required this.name,
    required this.code,
    required this.cohort,
    List<String>? students,
    List<Team>? teams,
    required this.createdAt,
  })  : students = students ?? [],
        teams = teams ?? [];

  final String id;
  String name;
  String code;
  String cohort;
  final List<String> students;
  final List<Team> teams;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'code': code,
        'cohort': cohort,
        'students': students,
        'teams': teams.map((e) => e.toJson()).toList(),
        'createdAt': createdAt.toIso8601String(),
      };

  factory Course.fromJson(Map<String, dynamic> j) => Course(
        id: j['id'] as String,
        name: j['name'] as String,
        code: j['code'] as String? ?? '',
        cohort: j['cohort'] as String? ?? '',
        students: _strings(j['students']),
        teams: (j['teams'] as List? ?? const [])
            .map((e) => Team.fromJson((e as Map).cast()))
            .toList(),
        createdAt: DateTime.parse(j['createdAt'] as String),
      );
}

enum FeedbackRelease { afterSubmission, afterDebrief, manual }

enum AssignmentStatus { open, paused, closed }

class Assignment {
  Assignment({
    required this.id,
    required this.courseId,
    required this.scenarioId,
    required this.title,
    this.conditions = 'standard',
    required this.dueDate,
    this.maxAttempts = 2,
    this.requireReflections = true,
    this.requireMemo = true,
    this.roundTimeLimitMinutes,
    this.feedbackRelease = FeedbackRelease.afterDebrief,
    this.status = AssignmentStatus.open,
    this.openRounds = 99,
    this.instructions = '',
    required this.createdAt,
  });

  final String id;
  final String courseId;
  final String scenarioId;
  String title;
  String conditions;
  DateTime dueDate;
  int maxAttempts;
  bool requireReflections;
  bool requireMemo;
  int? roundTimeLimitMinutes;
  FeedbackRelease feedbackRelease;

  /// Facilitation controls for live sessions.
  AssignmentStatus status;

  /// Highest round students may submit (live facilitation).
  int openRounds;
  String instructions;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'courseId': courseId,
        'scenarioId': scenarioId,
        'title': title,
        'conditions': conditions,
        'dueDate': dueDate.toIso8601String(),
        'maxAttempts': maxAttempts,
        'requireReflections': requireReflections,
        'requireMemo': requireMemo,
        'roundTimeLimitMinutes': roundTimeLimitMinutes,
        'feedbackRelease': feedbackRelease.name,
        'status': status.name,
        'openRounds': openRounds,
        'instructions': instructions,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Assignment.fromJson(Map<String, dynamic> j) => Assignment(
        id: j['id'] as String,
        courseId: j['courseId'] as String,
        scenarioId: j['scenarioId'] as String,
        title: j['title'] as String,
        conditions: j['conditions'] as String? ?? 'standard',
        dueDate: DateTime.parse(j['dueDate'] as String),
        maxAttempts: j['maxAttempts'] as int? ?? 2,
        requireReflections: j['requireReflections'] as bool? ?? true,
        requireMemo: j['requireMemo'] as bool? ?? true,
        roundTimeLimitMinutes: j['roundTimeLimitMinutes'] as int?,
        feedbackRelease: FeedbackRelease.values
            .byName(j['feedbackRelease'] as String? ?? 'afterDebrief'),
        status: AssignmentStatus.values.byName(j['status'] as String? ?? 'open'),
        openRounds: j['openRounds'] as int? ?? 99,
        instructions: j['instructions'] as String? ?? '',
        createdAt: DateTime.parse(j['createdAt'] as String),
      );
}

class RubricReview {
  RubricReview({
    required this.id,
    required this.sessionId,
    required this.reviewer,
    Map<String, int>? scores,
    Map<String, String>? comments,
    this.overall = '',
    this.transferComment = '',
    this.released = false,
    required this.updatedAt,
  })  : scores = scores ?? {},
        comments = comments ?? {};

  final String id;
  final String sessionId;
  String reviewer;

  /// Dimension id → level 1–4.
  final Map<String, int> scores;
  final Map<String, String> comments;
  String overall;
  String transferComment;
  bool released;
  DateTime updatedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'sessionId': sessionId,
        'reviewer': reviewer,
        'scores': scores,
        'comments': comments,
        'overall': overall,
        'transferComment': transferComment,
        'released': released,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory RubricReview.fromJson(Map<String, dynamic> j) => RubricReview(
        id: j['id'] as String,
        sessionId: j['sessionId'] as String,
        reviewer: j['reviewer'] as String? ?? '',
        scores: _map(j['scores']).cast<String, int>(),
        comments: _map(j['comments']).cast<String, String>(),
        overall: j['overall'] as String? ?? '',
        transferComment: j['transferComment'] as String? ?? '',
        released: j['released'] as bool? ?? false,
        updatedAt: DateTime.parse(j['updatedAt'] as String),
      );
}

enum PortfolioVisibility { private, sharedWithFaculty }

class PortfolioArtifact {
  PortfolioArtifact({
    required this.id,
    required this.sessionId,
    this.ownerId = '',
    required this.title,
    required this.selectedRounds,
    this.reasoning = '',
    this.reflection = '',
    this.doDifferently = '',
    this.includeFacultyFeedback = true,
    this.visibility = PortfolioVisibility.private,
    required this.createdAt,
  });

  final String id;
  final String sessionId;
  String ownerId;
  String title;
  List<int> selectedRounds;
  String reasoning;
  String reflection;
  String doDifferently;
  bool includeFacultyFeedback;
  PortfolioVisibility visibility;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'sessionId': sessionId,
        'ownerId': ownerId,
        'title': title,
        'selectedRounds': selectedRounds,
        'reasoning': reasoning,
        'reflection': reflection,
        'doDifferently': doDifferently,
        'includeFacultyFeedback': includeFacultyFeedback,
        'visibility': visibility.name,
        'createdAt': createdAt.toIso8601String(),
      };

  factory PortfolioArtifact.fromJson(Map<String, dynamic> j) =>
      PortfolioArtifact(
        id: j['id'] as String,
        sessionId: j['sessionId'] as String,
        ownerId: j['ownerId'] as String? ?? '',
        title: j['title'] as String,
        selectedRounds: (j['selectedRounds'] as List).cast<int>(),
        reasoning: j['reasoning'] as String? ?? '',
        reflection: j['reflection'] as String? ?? '',
        doDifferently: j['doDifferently'] as String? ?? '',
        includeFacultyFeedback: j['includeFacultyFeedback'] as bool? ?? true,
        visibility: PortfolioVisibility.values
            .byName(j['visibility'] as String? ?? 'private'),
        createdAt: DateTime.parse(j['createdAt'] as String),
      );
}

enum ReviewStage {
  draft,
  instructionalDesign,
  subjectExpertReview,
  technicalChecks,
  pilot,
  approved,
}

const reviewStageLabels = {
  ReviewStage.draft: 'Draft',
  ReviewStage.instructionalDesign: 'Instructional design',
  ReviewStage.subjectExpertReview: 'Subject-expert review',
  ReviewStage.technicalChecks: 'Technical and accounting checks',
  ReviewStage.pilot: 'Student and faculty pilot',
  ReviewStage.approved: 'Approved for release',
};

/// A scenario variant proposed from an internal template. Unrestricted
/// authoring is deliberately not offered; drafts move through review.
class ScenarioDraft {
  ScenarioDraft({
    required this.id,
    required this.templateId,
    required this.title,
    this.objectives = '',
    this.context = '',
    this.eventNotes = '',
    this.misconceptions = '',
    this.stage = ReviewStage.draft,
    List<String>? reviewLog,
    required this.updatedAt,
  }) : reviewLog = reviewLog ?? [];

  final String id;
  final String templateId;
  String title;
  String objectives;
  String context;
  String eventNotes;
  String misconceptions;
  ReviewStage stage;
  final List<String> reviewLog;
  DateTime updatedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'templateId': templateId,
        'title': title,
        'objectives': objectives,
        'context': context,
        'eventNotes': eventNotes,
        'misconceptions': misconceptions,
        'stage': stage.name,
        'reviewLog': reviewLog,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory ScenarioDraft.fromJson(Map<String, dynamic> j) => ScenarioDraft(
        id: j['id'] as String,
        templateId: j['templateId'] as String,
        title: j['title'] as String,
        objectives: j['objectives'] as String? ?? '',
        context: j['context'] as String? ?? '',
        eventNotes: j['eventNotes'] as String? ?? '',
        misconceptions: j['misconceptions'] as String? ?? '',
        stage: ReviewStage.values.byName(j['stage'] as String? ?? 'draft'),
        reviewLog: _strings(j['reviewLog']),
        updatedAt: DateTime.parse(j['updatedAt'] as String),
      );
}
