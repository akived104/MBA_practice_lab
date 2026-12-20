import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../content/catalog.dart';
import '../core/seeded_random.dart';
import '../engine/engine.dart';
import '../engine/registry.dart';
import 'models.dart';
export 'auth.dart' show Account, AuthException;
import 'auth.dart';
import 'coach.dart';
import 'news.dart';
import 'practice_case.dart';
import 'practice_coach.dart';
import 'round_advisor.dart';
import 'persistence.dart';

class SubmissionException implements Exception {
  SubmissionException(this.message);
  final String message;
  @override
  String toString() => message;
}

class WeakConcept {
  WeakConcept(this.conceptId, this.evidence);
  final String conceptId;
  final List<String> evidence;
}

/// Application state and the session/round coordinator.
///
/// All round state transitions go through [submitRound], which enforces the
/// engineering safeguards from the spec: one submission per round, no
/// submission while a facilitator has paused or not yet opened the round,
/// completed rounds are never rewritten, and the scenario version used is
/// pinned to the attempt.
class AppStore extends ChangeNotifier {
  AppStore(this._kv, {NewsService? news, this.coachClient, this.siteOrigin})
      : auth = AuthService(_kv),
        news = news ?? NewsService(_kv);

  final KeyValueStore _kv;
  final AuthService auth;

  /// Live headlines for the Insights tab.
  final NewsService news;

  /// Pre-accounts builds stored a single profile under this key.
  static const _kLegacyProfile = 'profile';
  static const _kProfiles = 'profiles';
  static const _kSessions = 'sessions';
  static const _kPortfolio = 'portfolio';
  static const _kCourses = 'courses';
  static const _kAssignments = 'assignments';
  static const _kReviews = 'reviews';
  static const _kDrafts = 'scenarioDrafts';
  static const _kAnalytics = 'analytics';
  static const _kReadPosts = 'readPosts';
  static const _kCoach = 'coachThreads';
  static const _kCoachServer = 'coachServer';
  static const _kPractice = 'practiceCoach';
  static const _kRoundAdvice = 'roundAdvice';

  /// Coach server compiled into the app with
  /// `--dart-define=COACH_URL=https://…` (and optionally COACH_ACCESS_CODE).
  static const defaultCoachServer = CoachServerConfig(
    url: String.fromEnvironment('COACH_URL'),
    accessCode: String.fromEnvironment('COACH_ACCESS_CODE'),
  );

  bool loaded = false;
  final Map<String, UserProfile> _profiles = {};
  UserProfile? _legacyProfile;
  final Map<String, SimSession> _sessions = {};
  final List<PortfolioArtifact> _portfolio = [];

  Account? get account => auth.current;

  /// Profile of the signed-in account (null until onboarding is done).
  UserProfile? get profile =>
      auth.currentId == null ? null : _profiles[auth.currentId];

  /// The signed-in account's portfolio items.
  List<PortfolioArtifact> get portfolio =>
      _portfolio.where((p) => p.ownerId == auth.currentId).toList();
  final List<Course> courses = [];
  final List<Assignment> assignments = [];
  final Map<String, RubricReview> reviews = {};
  final List<ScenarioDraft> scenarioDrafts = [];
  final List<EventLog> analytics = [];

  /// Insight posts each account has read, with the date first read.
  final Map<String, Map<String, DateTime>> _readPosts = {};

  /// HTTP client for the coach server (injected in tests).
  final http.Client? coachClient;
  final List<CoachThread> _coach = [];
  CoachServerConfig? _coachServer;

  /// Where the web app is served from (null off the web). The site may run
  /// the coach itself at `/api/coach` (a Netlify Edge Function).
  final Uri? siteOrigin;
  CoachServerConfig? _siteCoach;
  final List<PracticeCoachState> _practice = [];

  // ---------------------------------------------------------------- loading

  Future<void> load() async {
    try {
      await auth.load();
      final legacy = await _kv.read(_kLegacyProfile);
      if (legacy != null) _legacyProfile = UserProfile.fromJson(_decode(legacy));
      final profiles = await _kv.read(_kProfiles);
      if (profiles != null) {
        _decode(profiles).forEach((k, v) =>
            _profiles[k] = UserProfile.fromJson((v as Map).cast()));
      }
      final s = await _kv.read(_kSessions);
      if (s != null) {
        for (final e in (jsonDecode(s) as List)) {
          final session = SimSession.fromJson((e as Map).cast());
          _sessions[session.id] = session;
        }
      }
      _loadList(await _kv.read(_kPortfolio), _portfolio,
          (j) => PortfolioArtifact.fromJson(j));
      _loadList(await _kv.read(_kCourses), courses, (j) => Course.fromJson(j));
      _loadList(await _kv.read(_kAssignments), assignments,
          (j) => Assignment.fromJson(j));
      final r = <RubricReview>[];
      _loadList(await _kv.read(_kReviews), r, (j) => RubricReview.fromJson(j));
      for (final review in r) {
        reviews[review.sessionId] = review;
      }
      _loadList(await _kv.read(_kDrafts), scenarioDrafts,
          (j) => ScenarioDraft.fromJson(j));
      _loadList(
          await _kv.read(_kAnalytics), analytics, (j) => EventLog.fromJson(j));
      _loadList(await _kv.read(_kCoach), _coach, CoachThread.fromJson);
      _loadList(await _kv.read(_kPractice), _practice,
          PracticeCoachState.fromJson);
      final advice = await _kv.read(_kRoundAdvice);
      if (advice != null) {
        _decode(advice).forEach((sid, rounds) => _roundAdvice[sid] = {
              for (final e in (rounds as Map).entries)
                int.parse(e.key as String):
                    RoundAdvice.fromJson((e.value as Map).cast())
            });
      }
      final server = await _kv.read(_kCoachServer);
      if (server != null) _coachServer = CoachServerConfig.fromJson(_decode(server));
      final read = await _kv.read(_kReadPosts);
      if (read != null) {
        _decode(read).forEach((account, posts) => _readPosts[account] = {
              for (final e in (posts as Map).entries)
                e.key as String: DateTime.parse(e.value as String)
            });
      }
    } catch (e) {
      // Corrupt local data should not brick the app. Keep what loaded and
      // record the problem so it surfaces in the admin metrics.
      analytics.add(EventLog(DateTime.now(), 'load_error', '$e'));
    }
    loaded = true;
    notifyListeners();
  }

  Map<String, dynamic> _decode(String s) =>
      (jsonDecode(s) as Map).cast<String, dynamic>();

  void _loadList<T>(String? raw, List<T> into,
      T Function(Map<String, dynamic>) parse) {
    if (raw == null) return;
    into
      ..clear()
      ..addAll((jsonDecode(raw) as List)
          .map((e) => parse((e as Map).cast<String, dynamic>())));
  }

  Future<void> _saveSessions() => _kv.write(_kSessions,
      jsonEncode(_sessions.values.map((e) => e.toJson()).toList()));
  Future<void> _savePortfolio() => _kv.write(
      _kPortfolio, jsonEncode(_portfolio.map((e) => e.toJson()).toList()));
  Future<void> _saveCourses() => _kv.write(
      _kCourses, jsonEncode(courses.map((e) => e.toJson()).toList()));
  Future<void> _saveAssignments() => _kv.write(
      _kAssignments, jsonEncode(assignments.map((e) => e.toJson()).toList()));
  Future<void> _saveReviews() => _kv.write(
      _kReviews, jsonEncode(reviews.values.map((e) => e.toJson()).toList()));
  Future<void> _saveDrafts() => _kv.write(
      _kDrafts, jsonEncode(scenarioDrafts.map((e) => e.toJson()).toList()));
  Future<void> _saveAnalytics() {
    // Keep the product-event log bounded.
    if (analytics.length > 2000) {
      analytics.removeRange(0, analytics.length - 2000);
    }
    return _kv.write(
        _kAnalytics, jsonEncode(analytics.map((e) => e.toJson()).toList()));
  }

  Future<void> _track(String type, [String detail = '']) {
    analytics.add(EventLog(DateTime.now(), type, detail));
    return _saveAnalytics();
  }

  // ---------------------------------------------------------------- profile

  Future<void> _saveProfiles() => _kv.write(_kProfiles,
      jsonEncode(_profiles.map((k, v) => MapEntry(k, v.toJson()))));

  Future<void> saveProfile(UserProfile p) async {
    final id = auth.currentId;
    if (id == null) throw SubmissionException('Please log in first.');
    final isNew = _profiles[id] == null;
    _profiles[id] = p;
    await _saveProfiles();
    if (p.name.isNotEmpty && account?.name != p.name) await auth.rename(p.name);
    if (isNew) await _track('profile_created', p.role.name);
    notifyListeners();
  }

  // --------------------------------------------------------------- insights

  /// Posts the signed-in account has read, with the date first read.
  Map<String, DateTime> get readPosts =>
      Map.unmodifiable(_readPosts[auth.currentId] ?? const {});

  Future<void> _saveReadPosts() => _kv.write(
      _kReadPosts,
      jsonEncode(_readPosts.map((k, v) =>
          MapEntry(k, v.map((p, d) => MapEntry(p, d.toIso8601String()))))));

  Future<void> markPostRead(String postId) async {
    final id = auth.currentId;
    if (id == null) return;
    final mine = _readPosts.putIfAbsent(id, () => {});
    if (mine.containsKey(postId)) return;
    mine[postId] = DateTime.now();
    await _saveReadPosts();
    await _track('insight_read', postId);
    notifyListeners();
  }

  // ------------------------------------------------------------------ coach

  /// The coach server this device uses. Settings override the address
  /// compiled into the app.
  CoachServerConfig get coachServer {
    if (_coachServer?.isSet == true) return _coachServer!;
    if (defaultCoachServer.isSet) return defaultCoachServer;
    return _siteCoach ?? defaultCoachServer;
  }

  /// Looks for a coach run by the site itself at `/api/coach`, and uses it
  /// when its AI key is set. Without one, the app keeps the offline coach.
  Future<void> discoverSiteCoach() async {
    final origin = siteOrigin;
    if (origin == null || defaultCoachServer.isSet) return;
    final url = '${origin.origin}/api/coach';
    final client = coachClient ?? http.Client();
    try {
      final res = await client
          .get(Uri.parse('$url/health'))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return;
      final j = jsonDecode(res.body);
      if (j is Map && j['ok'] == true) {
        _siteCoach = CoachServerConfig(
            url: url, accessCode: defaultCoachServer.accessCode);
        notifyListeners();
      }
    } catch (_) {
      // No site coach (or the app shell came back): stay offline.
    } finally {
      if (coachClient == null) client.close();
    }
  }

  /// Whether the coach server address comes from Settings on this device.
  bool get coachServerCustom => _coachServer?.isSet == true;

  Future<void> saveCoachServer(CoachServerConfig config) async {
    _coachServer = config;
    if (config.isSet) {
      await _kv.write(_kCoachServer, jsonEncode(config.toJson()));
    } else {
      await _kv.delete(_kCoachServer);
    }
    notifyListeners();
  }

  RemoteCoach remoteCoach(CoachServerConfig config) =>
      RemoteCoach(config, client: coachClient);

  /// The AI coach when a server is configured, otherwise the offline one.
  CoachBackend coachBackend({bool offline = false}) =>
      !offline && coachServer.isSet
          ? remoteCoach(coachServer)
          : const OfflineCoach();

  /// The signed-in account's coach conversations, newest first.
  List<CoachThread> get myCoachThreads =>
      _coach.where((t) => t.ownerId == auth.currentId).toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  List<CoachThread> coachThreadsFor(String sessionId) =>
      myCoachThreads.where((t) => t.sessionId == sessionId).toList();

  CoachThread? coachThread(String id) {
    for (final t in _coach) {
      if (t.id == id) return t;
    }
    return null;
  }

  Future<void> _saveCoach() => _kv.write(
      _kCoach, jsonEncode(_coach.map((e) => e.toJson()).toList()));

  Future<void> saveCoachThread(CoachThread t) async {
    if (!_coach.any((x) => x.id == t.id)) {
      _coach.add(t);
      await _track('coach_started', t.mode.name);
    }
    await _saveCoach();
    notifyListeners();
  }

  Future<void> recordInterviewFeedback(
      CoachThread t, InterviewFeedback feedback) async {
    t.feedback = feedback;
    await _saveCoach();
    await _track('coach_feedback', feedback.automated ? 'offline' : 'ai');
    notifyListeners();
  }

  Future<void> deleteCoachThread(String id) async {
    _coach.removeWhere((t) => t.id == id);
    await _saveCoach();
    notifyListeners();
  }

  // --------------------------------------------------------- practice coach

  /// The practice coach agent when a server is configured, otherwise the
  /// rule-based one.
  PracticeCoachBackend practiceBackend({bool offline = false}) =>
      !offline && coachServer.isSet
          ? RemotePracticeCoach(remoteCoach(coachServer))
          : const OfflinePracticeCoach();

  /// The signed-in account's practice coach state.
  PracticeCoachState get practiceCoach {
    final id = auth.currentId ?? '';
    for (final p in _practice) {
      if (p.ownerId == id) return p;
    }
    final p = PracticeCoachState(ownerId: id);
    _practice.add(p);
    return p;
  }

  Future<void> _savePractice() => _kv.write(
      _kPractice, jsonEncode(_practice.map((e) => e.toJson()).toList()));

  Future<void> addPracticeTurn(AgentTurn turn) async {
    final p = practiceCoach;
    p.turns.add(turn);
    // Drill scores are the one action the agent records itself: it scores
    // an answer the student gave, and the student sees it in the reply.
    for (final a in turn.actions) {
      if (a.type == 'drill_score' && a.conceptId != null && a.score != null) {
        p.drills.add(DrillScore(
            conceptId: a.conceptId!,
            question: a.question,
            score: a.score!,
            feedback: a.feedback,
            at: turn.at,
            ai: turn.ai));
        await _track('drill_scored', turn.ai ? 'ai' : 'offline');
      }
    }
    await _savePractice();
    notifyListeners();
  }

  final Map<String, Map<int, RoundAdvice>> _roundAdvice = {};

  /// The business advisor's saved reading of a round, if the student asked.
  RoundAdvice? roundAdvice(String sessionId, int round) =>
      _roundAdvice[sessionId]?[round];

  Future<void> saveRoundAdvice(
      String sessionId, int round, RoundAdvice advice) async {
    (_roundAdvice[sessionId] ??= {})[round] = advice;
    notifyListeners();
    await _kv.write(
        _kRoundAdvice,
        jsonEncode({
          for (final e in _roundAdvice.entries)
            e.key: {
              for (final r in e.value.entries) '${r.key}': r.value.toJson()
            }
        }));
  }

  Future<void> savePracticePlan(SavedPlan? plan) async {
    practiceCoach.plan = plan;
    await _savePractice();
    if (plan != null) await _track('plan_saved', '${plan.steps.length}');
    notifyListeners();
  }

  Future<void> togglePlanStep(int index) async {
    final p = practiceCoach;
    final plan = p.plan;
    if (plan == null) return;
    final done = {...plan.done};
    if (!done.remove(index)) done.add(index);
    p.plan = plan.copyWith(done: done);
    await _savePractice();
    notifyListeners();
  }

  /// A practice case by id, from any account (faculty review included).
  PracticeCase? practiceCase(String? id) {
    if (id == null) return null;
    for (final p in _practice) {
      for (final c in p.cases) {
        if (c.id == id) return c;
      }
    }
    return null;
  }

  /// The round brief as the student sees it: the engine's brief, with the
  /// practice case's company swapped in when the attempt plays a case.
  RoundBrief briefFor(SimSession s, SimState state, int round) => caseBrief(
      practiceCase(s.caseId),
      s.scenarioId,
      engineFor(s.scenarioId).roundBrief(state, round, s.conditions));

  /// Scenario text (context, messages) as the student sees it in a case.
  String caseTextFor(SimSession s, String text) =>
      caseText(practiceCase(s.caseId), s.scenarioId, text);

  /// Saves a case the coach wrote, if it isn't saved yet.
  Future<void> savePracticeCase(PracticeCase c) async {
    final p = practiceCoach;
    if (p.cases.any((x) => x.id == c.id)) return;
    p.cases.add(c);
    await _savePractice();
    await _track('case_saved', '${c.scenarioId} ${c.difficulty.name}');
    notifyListeners();
  }

  /// Saves the case and starts an attempt at it: the engine runs with the
  /// case's conditions, a fresh seed and, for the hardest level, a time
  /// limit on every round.
  Future<SimSession> startPracticeCase(PracticeCase c) async {
    await savePracticeCase(c);
    return startSession(
      scenarioId: c.scenarioId,
      conditions: c.difficulty.conditions,
      roundTimeLimitMinutes: c.difficulty.roundTimeLimitMinutes,
      caseId: c.id,
    );
  }

  /// Clears the conversation; the saved plan and drill scores stay.
  Future<void> clearPracticeChat() async {
    practiceCoach.turns.clear();
    await _savePractice();
    notifyListeners();
  }

  // --------------------------------------------------------------- accounts

  /// Profile details from a pre-accounts install, offered to the first
  /// account created on the device.
  UserProfile? get legacyProfile => _legacyProfile;

  bool get hasLegacyData =>
      _legacyProfile != null ||
      _sessions.values.any((s) => s.ownerId.isEmpty && !s.demo);

  Future<void> signUp(
      {required String email,
      required String name,
      required String password}) async {
    await auth.signUp(email: email, name: name, password: password);
    // Data saved before accounts existed belongs to the first account.
    if (auth.accounts.length == 1 && hasLegacyData) {
      for (final s in _sessions.values) {
        if (s.ownerId.isEmpty && !s.demo) s.ownerId = auth.currentId!;
      }
      for (final p in _portfolio) {
        if (p.ownerId.isEmpty) p.ownerId = auth.currentId!;
      }
      if (_legacyProfile != null) {
        _profiles[auth.currentId!] = _legacyProfile!.copyWith(name: name.trim());
        _legacyProfile = null;
        await _kv.delete(_kLegacyProfile);
        await _saveProfiles();
      }
      await _saveSessions();
      await _savePortfolio();
    }
    await _track('signed_up');
    notifyListeners();
  }

  Future<void> logIn(String email, String password) async {
    await auth.logIn(email, password);
    await _track('logged_in');
    notifyListeners();
  }

  Future<void> logOut() async {
    await auth.logOut();
    notifyListeners();
  }

  Future<void> changePassword(String oldPw, String newPw) =>
      auth.changePassword(oldPw, newPw);

  // --------------------------------------------------------------- sessions

  List<SimSession> get sessions {
    final list = _sessions.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  /// The current user's own attempts (excludes generated demo data).
  List<SimSession> get mySessions => sessions
      .where((s) => !s.demo && s.ownerId == auth.currentId)
      .toList();

  SimSession? session(String id) => _sessions[id];

  int attemptsFor(String assignmentId) => _sessions.values
      .where((s) =>
          s.assignmentId == assignmentId &&
          !s.demo &&
          s.ownerId == auth.currentId)
      .length;

  Assignment? assignment(String? id) {
    if (id == null) return null;
    for (final a in assignments) {
      if (a.id == id) return a;
    }
    return null;
  }

  Future<SimSession> startSession({
    required String scenarioId,
    String conditions = 'standard',
    int? seed,
    String? assignmentId,
    String? replayOfId,
    String? replayKind,
    int? roundTimeLimitMinutes,
    String? caseId,
  }) async {
    final engine = engineFor(scenarioId);
    final a = assignment(assignmentId);
    if (a != null) {
      if (a.status == AssignmentStatus.closed) {
        throw SubmissionException('This assignment has been closed.');
      }
      if (attemptsFor(a.id) >= a.maxAttempts) {
        throw SubmissionException(
            'You have used all ${a.maxAttempts} attempts for this assignment.');
      }
    }
    final s = seed ?? DateTime.now().millisecondsSinceEpoch % 1000000007;
    final cond = a?.conditions ?? conditions;
    final now = DateTime.now();
    final state = engine.initialState(cond, s);
    final session = SimSession(
      id: newId('sess'),
      scenarioId: scenarioId,
      scenarioVersion: engine.version,
      conditions: cond,
      seed: s,
      studentName: profile?.name ?? account?.name ?? 'Student',
      ownerId: auth.currentId ?? '',
      assignmentId: a?.id,
      replayOfId: replayOfId,
      replayKind: replayKind,
      caseId: caseId,
      createdAt: now,
      updatedAt: now,
      initialState: state,
      roundTimeLimitMinutes: a?.roundTimeLimitMinutes ?? roundTimeLimitMinutes,
      events: [
        EventLog(now, 'session_started',
            'v${engine.version} · $cond · seed $s${replayKind != null ? ' · replay ($replayKind)' : ''}'),
      ],
    );
    session.draftDecisions = engine.defaultDecisions(state, 1, cond);
    _sessions[session.id] = session;
    await _saveSessions();
    await _track(replayOfId != null ? 'replay_started' : 'scenario_started',
        scenarioId);
    notifyListeners();
    return session;
  }

  /// Replay with the same seed and conditions (controlled comparison), or
  /// under the alternative conditions (transfer/robustness).
  Future<SimSession> startReplay(SimSession original, {required bool sameConditions}) {
    return startSession(
      scenarioId: original.scenarioId,
      conditions: sameConditions
          ? original.conditions
          : (original.conditions == 'standard' ? 'alternative' : 'standard'),
      seed: sameConditions ? original.seed : original.seed + 7,
      replayOfId: original.id,
      replayKind: sameConditions ? 'same' : 'new',
      roundTimeLimitMinutes: original.roundTimeLimitMinutes,
      caseId: original.caseId,
    );
  }

  Future<void> saveReadiness(String sessionId, Map<int, int> answers) async {
    final s = _require(sessionId);
    s.readinessAnswers = answers;
    s.updatedAt = DateTime.now();
    s.events.add(EventLog(DateTime.now(), 'readiness_checked',
        '${_readinessScore(s)}/${scenarioById(s.scenarioId).readinessCheck.length} correct'));
    await _saveSessions();
    notifyListeners();
  }

  int _readinessScore(SimSession s) {
    final qs = scenarioById(s.scenarioId).readinessCheck;
    var n = 0;
    s.readinessAnswers.forEach((i, a) {
      if (i < qs.length && qs[i].correct == a) n++;
    });
    return n;
  }

  Future<void> savePlan(String sessionId, SessionPlan plan) async {
    final s = _require(sessionId);
    if (!plan.isComplete) {
      throw SubmissionException(
          'Record your objective, assumptions and initial strategy first.');
    }
    s.plan = plan;
    if (s.status == SessionStatus.preparing) {
      s.status = SessionStatus.inProgress;
      s.roundStartedAt = DateTime.now();
      s.events.add(EventLog(DateTime.now(), 'plan_recorded'));
    }
    s.updatedAt = DateTime.now();
    await _saveSessions();
    notifyListeners();
  }

  /// Saves in-progress decisions and journal. Does not notify listeners so
  /// that typing does not rebuild the whole workspace.
  Future<void> saveDraft(String sessionId,
      {Decisions? decisions, JournalEntry? journal}) async {
    final s = _sessions[sessionId];
    if (s == null || s.status != SessionStatus.inProgress) return;
    if (decisions != null) s.draftDecisions = Map.of(decisions);
    if (journal != null) s.draftJournal = journal;
    s.updatedAt = DateTime.now();
    await _saveSessions();
  }

  /// Blocking reasons a round cannot be submitted right now (assignment
  /// facilitation state, version changes, pending reflection).
  String? submissionBlocker(SimSession s) {
    final engine = engineFor(s.scenarioId);
    if (s.scenarioVersion != engine.version) {
      return 'This attempt was started with model version '
          '${s.scenarioVersion}; the current version is ${engine.version}. '
          'Completed rounds are preserved, but new rounds must be played in '
          'a new attempt so results stay reproducible.';
    }
    if (s.status != SessionStatus.inProgress) {
      return 'This session is not accepting decisions.';
    }
    if (s.awaitingReflection) {
      return 'Complete the reflection on Round ${s.rounds.last.round} first.';
    }
    final a = assignment(s.assignmentId);
    if (a != null) {
      if (a.status == AssignmentStatus.paused) {
        return 'Your instructor has paused this session. Your draft is saved.';
      }
      if (a.status == AssignmentStatus.closed) {
        return 'Your instructor has closed this session.';
      }
      if (s.nextRound > a.openRounds) {
        return 'Round ${s.nextRound} has not been opened by your instructor '
            'yet. Your draft is saved.';
      }
    }
    return null;
  }

  DateTime? roundDeadline(SimSession s) {
    final limit = s.roundTimeLimitMinutes;
    if (limit == null || s.roundStartedAt == null) return null;
    return s.roundStartedAt!.add(Duration(minutes: limit));
  }

  Future<RoundRecord> submitRound({
    required String sessionId,
    required int round,
    required Decisions decisions,
    required JournalEntry journal,
  }) async {
    final s = _require(sessionId);
    final engine = engineFor(s.scenarioId);

    // Duplicate or out-of-order submission: never advance a round twice.
    if (round != s.nextRound) {
      throw SubmissionException(round < s.nextRound
          ? 'Round $round has already been submitted.'
          : 'Round $round is not the current round.');
    }
    if (round > engine.roundCount) {
      throw SubmissionException('All rounds have been played.');
    }
    final blocker = submissionBlocker(s);
    if (blocker != null) throw SubmissionException(blocker);

    final missing = journal.missingFields();
    if (missing.isNotEmpty) {
      throw SubmissionException(
          'Complete the decision journal: ${missing.join(', ')}.');
    }
    final state = s.currentState;
    final errors = engine
        .validate(state, decisions, round, s.conditions)
        .where((i) => i.isError)
        .toList();
    if (errors.isNotEmpty) {
      throw SubmissionException(errors.map((e) => e.message).join(' '));
    }

    final RoundResult result;
    try {
      result = engine.simulate(state, decisions, round, s.conditions, s.seed);
    } catch (e) {
      await _track('calculation_error', '${s.scenarioId} r$round: $e');
      throw SubmissionException(
          'The simulation could not calculate this round. Your decisions '
          'are saved; please try again.');
    }

    final predicted = journal.predictedValue;
    final reasoning = <FeedbackItem>[
      ...engine.reasoningHints(
        before: state,
        decisions: decisions,
        result: result,
        predicted: predicted,
        assumptions: journal.assumptions,
      ),
      ..._calibrationFeedback(engine, journal, result),
    ];

    final deadline = roundDeadline(s);
    final now = DateTime.now();
    final record = RoundRecord(
      round: round,
      decisions: Map.of(decisions),
      journal: journal,
      result: result,
      reasoning: reasoning,
      submittedAt: now,
      lateSubmission: deadline != null && now.isAfter(deadline),
    );
    s.rounds.add(record);
    s.events.add(EventLog(now, 'round_submitted',
        'Round $round${record.lateSubmission ? ' (after deadline)' : ''}'));
    s.draftJournal = const JournalEntry();
    if (round < engine.roundCount) {
      s.draftDecisions = engine.defaultDecisions(
          result.state, round + 1, s.conditions,
          previous: decisions);
    } else {
      s.draftDecisions = {};
    }
    s.roundStartedAt = null;
    s.updatedAt = now;
    await _saveSessions();
    await _track('round_submitted', '${s.scenarioId} r$round');
    notifyListeners();
    return record;
  }

  List<FeedbackItem> _calibrationFeedback(
      ScenarioEngine engine, JournalEntry j, RoundResult r) {
    final predicted = j.predictedValue;
    final actual = r.metrics[engine.predictionMetric];
    if (predicted == null || actual == null) return const [];
    final scale = math.max(actual.abs(), 1.0);
    final error = (predicted - actual).abs() / scale;
    if (j.confidence >= 4 && error > 0.25) {
      return const [
        FeedbackItem('You were highly confident, but your prediction was off '
            'by more than 25%. Which piece of evidence would have warned you?')
      ];
    }
    if (j.confidence <= 2 && error < 0.05) {
      return const [
        FeedbackItem('Your prediction was within 5% even though you were not '
            'confident. Your reasoning may be stronger than you think — note '
            'what you relied on.')
      ];
    }
    return const [];
  }

  Future<void> savePostReflection(
      String sessionId, int round, PostReflection post) async {
    final s = _require(sessionId);
    if (!post.isComplete) {
      throw SubmissionException(
          'Note which assumption failed (or held) and your next adjustment.');
    }
    final record = s.rounds.firstWhere((r) => r.round == round,
        orElse: () => throw SubmissionException('Unknown round.'));
    record.post = post;
    final engine = engineFor(s.scenarioId);
    if (round == engine.roundCount) {
      s.status = SessionStatus.debrief;
      s.events.add(EventLog(DateTime.now(), 'debrief_started'));
    } else if (s.status == SessionStatus.inProgress) {
      s.roundStartedAt = DateTime.now();
    }
    s.updatedAt = DateTime.now();
    await _saveSessions();
    await _track('reflection_completed', '${s.scenarioId} r$round');
    notifyListeners();
  }

  Future<void> saveDebrief(String sessionId, Debrief d) async {
    final s = _require(sessionId);
    if (s.status == SessionStatus.completed) return;
    s.debrief = d;
    s.updatedAt = DateTime.now();
    await _saveSessions();
  }

  List<String> debriefMissing(SimSession s) {
    final engine = engineFor(s.scenarioId);
    final a = assignment(s.assignmentId);
    final d = s.debrief;
    final needReflections = a?.requireReflections ?? true;
    final needMemo = a?.requireMemo ?? true;
    return [
      if (needReflections &&
          List.generate(engine.debriefQuestions.length, (i) => i)
              .any((i) => (d.reflections[i] ?? '').trim().isEmpty))
        'answers to the reflection questions',
      if (needMemo && d.memo.trim().split(RegExp(r'\s+')).length < 100)
        'a management memo of at least 100 words',
      if (d.transferChoice == null) 'an answer to the transfer question',
      if (d.transferAnswer.trim().isEmpty) 'your transfer explanation',
      if (d.doDifferently.trim().isEmpty) '"what I would do differently"',
    ];
  }

  Future<void> completeSession(String sessionId) async {
    final s = _require(sessionId);
    if (s.status == SessionStatus.completed) return;
    if (s.status != SessionStatus.debrief) {
      throw SubmissionException('Finish all rounds before completing.');
    }
    final missing = debriefMissing(s);
    if (missing.isNotEmpty) {
      throw SubmissionException('Please add ${missing.join(', ')}.');
    }
    s.status = SessionStatus.completed;
    s.completedAt = DateTime.now();
    s.updatedAt = s.completedAt!;
    s.events.add(EventLog(s.completedAt!, 'session_completed'));
    await _saveSessions();
    await _track('scenario_completed', s.scenarioId);
    notifyListeners();
  }

  Future<void> challengeFeedback(
      String sessionId, int round, String feedback, String note) async {
    final s = _require(sessionId);
    s.challenges.add(FeedbackChallenge(round, feedback, note, DateTime.now()));
    s.updatedAt = DateTime.now();
    await _saveSessions();
    await _track('feedback_challenged', s.scenarioId);
    notifyListeners();
  }

  Future<void> deleteSession(String sessionId) async {
    _sessions.remove(sessionId);
    _portfolio.removeWhere((p) => p.sessionId == sessionId);
    reviews.remove(sessionId);
    await _saveSessions();
    await _savePortfolio();
    await _saveReviews();
    notifyListeners();
  }

  /// Whether concept and reasoning feedback may be shown for this session
  /// (the faculty can delay explanations until after the debrief).
  bool automatedFeedbackVisible(SimSession s) {
    final a = assignment(s.assignmentId);
    if (a == null) return true;
    switch (a.feedbackRelease) {
      case FeedbackRelease.afterSubmission:
        return true;
      case FeedbackRelease.afterDebrief:
        return s.status == SessionStatus.completed;
      case FeedbackRelease.manual:
        return reviews[s.id]?.released ?? false;
    }
  }

  RubricReview? releasedReview(String sessionId) {
    final r = reviews[sessionId];
    return (r != null && r.released) ? r : null;
  }

  SimSession _require(String id) {
    final s = _sessions[id];
    if (s == null) throw SubmissionException('Session not found.');
    return s;
  }

  // -------------------------------------------------------------- portfolio

  Future<void> savePortfolioArtifact(PortfolioArtifact a) async {
    a.ownerId = auth.currentId ?? '';
    _portfolio.removeWhere((p) => p.id == a.id);
    _portfolio.insert(0, a);
    await _savePortfolio();
    await _track('portfolio_saved');
    notifyListeners();
  }

  Future<void> deletePortfolioArtifact(String id) async {
    _portfolio.removeWhere((p) => p.id == id);
    await _savePortfolio();
    notifyListeners();
  }

  // ---------------------------------------------------------------- faculty

  Future<void> saveCourse(Course c) async {
    courses.removeWhere((x) => x.id == c.id);
    courses.add(c);
    await _saveCourses();
    notifyListeners();
  }

  Future<void> deleteCourse(String id) async {
    courses.removeWhere((c) => c.id == id);
    assignments.removeWhere((a) => a.courseId == id);
    await _saveCourses();
    await _saveAssignments();
    notifyListeners();
  }

  Future<void> saveAssignment(Assignment a) async {
    final existing = assignments.indexWhere((x) => x.id == a.id);
    if (existing >= 0) {
      assignments[existing] = a;
    } else {
      assignments.add(a);
    }
    await _saveAssignments();
    notifyListeners();
  }

  Future<void> deleteAssignment(String id) async {
    assignments.removeWhere((a) => a.id == id);
    await _saveAssignments();
    notifyListeners();
  }

  Future<void> saveReview(RubricReview r) async {
    r.updatedAt = DateTime.now();
    reviews[r.sessionId] = r;
    await _saveReviews();
    if (r.released) await _track('feedback_released');
    notifyListeners();
  }

  Future<void> saveScenarioDraft(ScenarioDraft d) async {
    d.updatedAt = DateTime.now();
    scenarioDrafts.removeWhere((x) => x.id == d.id);
    scenarioDrafts.insert(0, d);
    await _saveDrafts();
    notifyListeners();
  }

  Future<void> deleteScenarioDraft(String id) async {
    scenarioDrafts.removeWhere((x) => x.id == id);
    await _saveDrafts();
    notifyListeners();
  }

  // ------------------------------------------------------- learning signals

  /// Concepts to practise, each with the evidence behind the suggestion.
  List<WeakConcept> weakConcepts() {
    final evidence = <String, List<String>>{};
    void add(String id, String why) {
      if (id.isEmpty) return;
      (evidence[id] ??= []).add(why);
    }

    final p = profile;
    if (p != null) {
      p.diagnostics.forEach((subjectId, result) {
        final qs = diagnostics[subjectId] ?? const [];
        result.answers.forEach((i, a) {
          if (i < qs.length && qs[i].correct != a) {
            add(qs[i].conceptId, 'Diagnostic question in '
                '${subjects.firstWhere((s) => s.id == subjectId).name}');
          }
        });
      });
    }
    for (final s in mySessions) {
      final info = scenarioById(s.scenarioId);
      s.readinessAnswers.forEach((i, a) {
        if (i < info.readinessCheck.length &&
            info.readinessCheck[i].correct != a) {
          add(info.readinessCheck[i].conceptId,
              'Readiness check for ${info.title}');
        }
      });
      final t = engineFor(s.scenarioId).transfer;
      if (s.status == SessionStatus.completed &&
          s.debrief.transferChoice != null &&
          s.debrief.transferChoice != t.correctIndex) {
        add(info.conceptIds.first, 'Transfer question after ${info.title}');
      }
      for (final r in s.rounds) {
        for (final f in r.reasoning) {
          if (f.conceptId != null) {
            add(f.conceptId!, 'Reasoning feedback, ${info.title} round '
                '${r.round}');
          }
        }
      }
    }
    final list = evidence.entries
        .map((e) => WeakConcept(e.key, e.value.toSet().toList()))
        .toList()
      ..sort((a, b) => b.evidence.length.compareTo(a.evidence.length));
    return list;
  }

  /// A suggested starting point based on the profile and diagnostics.
  List<String> recommendations() {
    final p = profile;
    final out = <String>[];
    final subjectsOfInterest = (p?.subjects.isNotEmpty ?? false)
        ? p!.subjects
        : subjects.where((s) => subjectAvailable(s.id)).map((s) => s.id).toList();
    for (final sid in subjectsOfInterest) {
      final scen = scenarios.where((s) => s.subjectId == sid).toList();
      if (scen.isEmpty) continue;
      // The first scenario in the subject that has not been completed.
      final open = scen.where((x) => !mySessions.any((s) =>
          s.scenarioId == x.id && s.status == SessionStatus.completed));
      if (open.isEmpty) continue;
      final sc = open.first;
      final diag = p?.diagnostics[sid];
      final qs = diagnostics[sid] ?? const [];
      final wrong = <String>{};
      diag?.answers.forEach((i, a) {
        if (i < qs.length && qs[i].correct != a) wrong.add(qs[i].conceptId);
      });
      final prereq = sc.prerequisiteConceptIds
          .map(conceptById)
          .whereType<Concept>()
          .toList();
      if (wrong.isNotEmpty && prereq.isNotEmpty) {
        out.add('Start with ${prereq.first.name} before attempting the '
            '${sc.title} simulation.');
      } else {
        out.add('You look ready for ${sc.title} (${sc.durationLabel}).');
      }
    }
    return out;
  }

  // ---------------------------------------------------------- product data

  Map<String, num> productMetrics() {
    final real = _sessions.values.toList();
    final started = real.length;
    final completed =
        real.where((s) => s.status == SessionStatus.completed).length;
    final roundsPlayed = real.fold<int>(0, (a, s) => a + s.rounds.length);
    final reflections = real.fold<int>(
        0, (a, s) => a + s.rounds.where((r) => r.post != null).length);
    final byStudent = <String, Set<String>>{};
    for (final s in real) {
      (byStudent[s.studentName] ??= {}).add(s.scenarioId);
    }
    final secondScenario =
        byStudent.values.where((v) => v.length > 1).length;
    final replays = real.where((s) => s.replayOfId != null).toList();
    final changedRationale = replays.where((r) {
      final orig = _sessions[r.replayOfId];
      if (orig == null || orig.rounds.isEmpty || r.rounds.isEmpty) {
        return false;
      }
      return orig.rounds.first.journal.assumptions.trim() !=
          r.rounds.first.journal.assumptions.trim();
    }).length;
    final errors =
        analytics.where((e) => e.type == 'calculation_error').length;
    final challenges = real.fold<int>(0, (a, s) => a + s.challenges.length);
    return {
      'started': started,
      'completed': completed,
      'completionRate': started == 0 ? 0 : completed / started,
      'roundsPlayed': roundsPlayed,
      'reflectionRate': roundsPlayed == 0 ? 0 : reflections / roundsPlayed,
      'secondScenario': secondScenario,
      'replays': replays.length,
      'replaysChangedRationale': changedRationale,
      'calculationErrors': errors,
      'feedbackChallenges': challenges,
      'facultyReuse': assignments
          .map((a) => a.scenarioId)
          .fold<Map<String, int>>({}, (m, id) => m..[id] = (m[id] ?? 0) + 1)
          .values
          .where((n) => n > 1)
          .length,
    };
  }

  // ------------------------------------------------------------ data rights

  /// A backup of the signed-in account's progress. It can be restored on
  /// another device or browser with [restoreBackup].
  String exportMyData() {
    final mine = mySessions;
    return const JsonEncoder.withIndent('  ').convert({
      'format': 'mba-practice-lab-backup',
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'notice': 'All simulation content is simulated and for learning only.',
      'account': {'email': account?.email, 'name': account?.name},
      'profile': profile?.toJson(),
      'sessions': mine.map((e) => e.toJson()).toList(),
      'portfolio': portfolio.map((e) => e.toJson()).toList(),
      'readPosts':
          readPosts.map((k, v) => MapEntry(k, v.toIso8601String())),
      'coach': myCoachThreads.map((e) => e.toJson()).toList(),
      'practiceCoach': practiceCoach.toJson(),
      'reviews': [
        for (final s in mine)
          if (reviews[s.id]?.released == true) reviews[s.id]!.toJson()
      ],
    });
  }

  /// Everything stored on this device (faculty/administrator export).
  String exportAllData() => const JsonEncoder.withIndent('  ').convert({
        'exportedAt': DateTime.now().toIso8601String(),
        'notice': 'All simulation content is simulated and for learning only.',
        'accounts': [
          for (final a in auth.accounts)
            {'id': a.id, 'email': a.email, 'name': a.name}
        ],
        'profiles': _profiles.map((k, v) => MapEntry(k, v.toJson())),
        'sessions': _sessions.values.map((e) => e.toJson()).toList(),
        'portfolio': _portfolio.map((e) => e.toJson()).toList(),
        'courses': courses.map((e) => e.toJson()).toList(),
        'assignments': assignments.map((e) => e.toJson()).toList(),
        'reviews': reviews.values.map((e) => e.toJson()).toList(),
        'scenarioDrafts': scenarioDrafts.map((e) => e.toJson()).toList(),
      });

  /// Imports a backup into the signed-in account. Attempts already present
  /// are kept as they are. Returns the number of attempts imported.
  Future<int> restoreBackup(String raw) async {
    final id = auth.currentId;
    if (id == null) throw SubmissionException('Please log in first.');
    final Map<String, dynamic> j;
    try {
      j = _decode(raw);
    } catch (_) {
      throw SubmissionException('That is not a valid backup file.');
    }
    if (j['format'] != 'mba-practice-lab-backup') {
      throw SubmissionException('That is not an MBA Practice Lab backup.');
    }
    var imported = 0;
    for (final e in (j['sessions'] as List? ?? const [])) {
      final s = SimSession.fromJson((e as Map).cast());
      if (_sessions.containsKey(s.id) || !engines.containsKey(s.scenarioId)) {
        continue;
      }
      s.ownerId = id;
      _sessions[s.id] = s;
      imported++;
    }
    for (final e in (j['portfolio'] as List? ?? const [])) {
      final a = PortfolioArtifact.fromJson((e as Map).cast());
      if (_portfolio.any((x) => x.id == a.id)) continue;
      a.ownerId = id;
      _portfolio.add(a);
    }
    for (final e in (j['reviews'] as List? ?? const [])) {
      final r = RubricReview.fromJson((e as Map).cast());
      reviews.putIfAbsent(r.sessionId, () => r);
    }
    final read = _readPosts.putIfAbsent(id, () => {});
    ((j['readPosts'] as Map?) ?? const {}).forEach((k, v) {
      read.putIfAbsent(k as String, () => DateTime.parse(v as String));
    });
    await _saveReadPosts();
    for (final e in (j['coach'] as List? ?? const [])) {
      final t = CoachThread.fromJson((e as Map).cast());
      if (_coach.any((x) => x.id == t.id)) continue;
      t.ownerId = id;
      _coach.add(t);
    }
    await _saveCoach();
    final pc = j['practiceCoach'];
    if (pc is Map) {
      final restored = PracticeCoachState.fromJson(pc.cast());
      final mine = practiceCoach;
      if (mine.turns.isEmpty) mine.turns.addAll(restored.turns);
      mine.plan ??= restored.plan;
      for (final c in restored.cases) {
        if (!mine.cases.any((x) => x.id == c.id)) mine.cases.add(c);
      }
      for (final d in restored.drills) {
        if (!mine.drills.any((x) => x.at == d.at && x.conceptId == d.conceptId)) {
          mine.drills.add(d);
        }
      }
      await _savePractice();
    }
    if (profile == null && j['profile'] != null) {
      _profiles[id] = UserProfile.fromJson((j['profile'] as Map).cast());
      await _saveProfiles();
    }
    await _saveSessions();
    await _savePortfolio();
    await _saveReviews();
    await _track('backup_restored', '$imported');
    notifyListeners();
    return imported;
  }

  /// Deletes the signed-in account, its profile, attempts, portfolio and
  /// the reviews of its attempts.
  Future<void> deleteMyAccount() async {
    final id = auth.currentId;
    if (id == null) return;
    final mine = _sessions.values.where((s) => s.ownerId == id).toList();
    for (final s in mine) {
      _sessions.remove(s.id);
      reviews.remove(s.id);
    }
    _portfolio.removeWhere((p) => p.ownerId == id);
    _profiles.remove(id);
    _readPosts.remove(id);
    _coach.removeWhere((t) => t.ownerId == id);
    _practice.removeWhere((p) => p.ownerId == id);
    await _saveCoach();
    await _savePractice();
    await _saveReadPosts();
    await _saveSessions();
    await _savePortfolio();
    await _saveReviews();
    await _saveProfiles();
    await auth.deleteCurrent();
    notifyListeners();
  }

  /// Wipes every account and all data on this device.
  Future<void> deleteAllData() async {
    for (final k in [
      _kLegacyProfile,
      _kProfiles,
      _kSessions,
      _kPortfolio,
      _kCourses,
      _kAssignments,
      _kReviews,
      _kDrafts,
      _kAnalytics,
      _kReadPosts,
      _kCoach,
      _kCoachServer,
      _kPractice,
      'accounts',
      'currentAccount',
    ]) {
      await _kv.delete(k);
    }
    _profiles.clear();
    _legacyProfile = null;
    _sessions.clear();
    _portfolio.clear();
    courses.clear();
    assignments.clear();
    reviews.clear();
    scenarioDrafts.clear();
    analytics.clear();
    _readPosts.clear();
    _coach.clear();
    _practice.clear();
    _coachServer = null;
    await auth.load();
    notifyListeners();
  }

  // -------------------------------------------------------------- demo data

  /// Generates clearly labelled sample attempts so faculty can explore the
  /// class dashboard and review tools before real students participate.
  Future<int> generateDemoClass({int perScenario = 8}) async {
    const names = [
      'Aditi S.', 'Bharat K.', 'Chen L.', 'Divya R.', 'Emeka O.', 'Farah N.',
      'Gaurav P.', 'Hana M.', 'Ishaan T.', 'Julia W.', 'Karan D.', 'Leela V.',
    ];
    var created = 0;
    for (final info in scenarios) {
      final engine = engineFor(info.id);
      for (var i = 0; i < perScenario; i++) {
        final rng = SeededRandom(info.id.hashCode ^ (i * 977));
        final seed = 1000 + i * 37;
        final now = DateTime.now().subtract(Duration(hours: i * 5 + 1));
        final session = SimSession(
          id: newId('demo'),
          scenarioId: info.id,
          scenarioVersion: engine.version,
          conditions: 'standard',
          seed: seed,
          studentName: names[i % names.length],
          status: SessionStatus.inProgress,
          createdAt: now,
          updatedAt: now,
          initialState: engine.initialState('standard', seed),
          demo: true,
          plan: const SessionPlan(
              objective: 'Sample objective',
              assumptions: 'Sample assumptions',
              strategy: 'Sample strategy'),
        );
        var state = session.initialState;
        Decisions? prev;
        for (var r = 1; r <= engine.roundCount; r++) {
          final d = engine.defaultDecisions(state, r, 'standard',
              previous: prev);
          _randomise(engine, state, r, d, rng);
          var issues = engine.validate(state, d, r, 'standard');
          if (issues.any((x) => x.isError)) {
            for (final k in ['borrow', 'repay']) {
              if (d.containsKey(k)) d[k] = 0.0;
            }
            issues = engine.validate(state, d, r, 'standard');
          }
          if (issues.any((x) => x.isError)) {
            d
              ..clear()
              ..addAll(engine.defaultDecisions(state, r, 'standard',
                  previous: prev));
          }
          final result = engine.simulate(state, d, r, 'standard', seed);
          final actual = result.metrics[engine.predictionMetric]!;
          final journal = JournalEntry(
            objective: 'Keep the business healthy this ${engine.roundUnit.toLowerCase()}.',
            informationUsed: const ['balance'],
            assumptions: _demoAssumption(info.id, rng),
            rejectedAlternative: 'A more aggressive option.',
            expectation: 'Roughly stable results.',
            predictedValue: actual * rng.range(0.7, 1.35),
            confidence: 1 + (rng.nextDouble() * 5).floor().clamp(0, 4),
          );
          final rec = RoundRecord(
            round: r,
            decisions: d,
            journal: journal,
            result: result,
            reasoning: [
              ...engine.reasoningHints(
                  before: state,
                  decisions: d,
                  result: result,
                  predicted: journal.predictedValue,
                  assumptions: journal.assumptions),
              ..._calibrationFeedback(engine, journal, result),
            ],
            post: const PostReflection(
                assumptionFailed: 'Collections timing.',
                nextAdjustment: 'Plan financing earlier.'),
            submittedAt: now.add(Duration(minutes: r * 6)),
          );
          session.rounds.add(rec);
          state = result.state;
          prev = d;
        }
        final complete = rng.nextDouble() < 0.75;
        session.status =
            complete ? SessionStatus.completed : SessionStatus.debrief;
        if (complete) {
          session.completedAt = now.add(const Duration(minutes: 45));
          session.debrief = Debrief(
            reflections: {
              for (var q = 0; q < engine.debriefQuestions.length; q++)
                q: 'Sample reflection.'
            },
            memo: 'Sample memo (demo data). ' * 30,
            transferChoice: rng.nextDouble() < 0.65
                ? engine.transfer.correctIndex
                : (engine.transfer.correctIndex + 1) %
                    engine.transfer.options.length,
            transferAnswer: 'Sample transfer explanation.',
            doDifferently: 'Plan ahead for known events.',
          );
        }
        _sessions[session.id] = session;
        created++;
      }
    }
    await _saveSessions();
    notifyListeners();
    return created;
  }

  Future<void> clearDemoData() async {
    final ids =
        _sessions.values.where((s) => s.demo).map((s) => s.id).toList();
    for (final id in ids) {
      _sessions.remove(id);
      reviews.remove(id);
    }
    await _saveSessions();
    await _saveReviews();
    notifyListeners();
  }

  String _demoAssumption(String scenarioId, SeededRandom rng) {
    const options = {
      'growing-sales-shrinking-cash': [
        'Higher sales will increase profit and cash.',
        'Collections will arrive on schedule; longer terms will lift sales.',
        'Receivables will grow, so I need facility headroom.',
      ],
      'price-volume-dilemma': [
        'A lower price will increase revenue.',
        'Demand is elastic, but margin per unit matters more.',
        'Discounts will raise volume without lasting effects.',
      ],
      'capacity-bottleneck': [
        'Releasing more will increase output.',
        'Assembly is the constraint; overtime there raises output.',
        'Overtime is cheap capacity.',
      ],
    };
    final list = options[scenarioId] ??
        const [
          'Last round\'s pattern will continue.',
          'The evidence room points to a change I need to plan for.',
          'This decision trades a short-term gain for a longer-term cost.',
        ];
    return list[(rng.nextDouble() * list.length).floor()];
  }

  void _randomise(ScenarioEngine engine, SimState state, int round,
      Decisions d, SeededRandom rng) {
    for (final spec in engine.decisionSpecs(state, round, 'standard')) {
      switch (spec.kind) {
        case DecisionKind.slider:
          if (spec.max <= spec.min) break;
          final steps = ((spec.max - spec.min) / spec.step).floor();
          // Bias towards the middle of the range for realism.
          final t = (rng.nextDouble() + rng.nextDouble()) / 2;
          d[spec.id] = spec.min + (steps * t).round() * spec.step;
          if (spec.id == 'borrow' || spec.id == 'repay') {
            d[spec.id] = rng.nextDouble() < 0.5 ? 0.0 : d[spec.id];
          }
        case DecisionKind.choice:
          d[spec.id] = spec.options[
                  (rng.nextDouble() * spec.options.length).floor()]
              .value;
        case DecisionKind.toggle:
          d[spec.id] = rng.nextDouble() < 0.5;
      }
    }
    if (numOf(d, 'borrow') > 0 && numOf(d, 'repay') > 0) d['repay'] = 0.0;
  }
}
