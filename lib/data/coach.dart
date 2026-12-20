import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart' show newId;

/// What the case coach is doing in a conversation.
enum CoachMode { debrief, interview, boardroom }

/// Decision-quality dimensions of the Boardroom Challenge and their weights
/// (from the BizSim scope document; illustrative, to validate in pilots).
const boardroomWeights = {
  'Financial performance': 0.30,
  'Market performance': 0.20,
  'Operational efficiency': 0.20,
  'Strategic decision-making': 0.20,
  'Risk management': 0.10,
};

/// One board member's comment on the student's defence.
class BoardNote {
  const BoardNote(this.member, this.note);

  /// CFO, CMO, COO or CEO.
  final String member;
  final String note;

  Map<String, dynamic> toJson() => {'member': member, 'note': note};
  factory BoardNote.fromJson(Map<String, dynamic> j) =>
      BoardNote(j['member'] as String? ?? '', j['note'] as String? ?? '');
}

class CoachTurn {
  const CoachTurn(this.role, this.text, this.at, {this.voice});

  /// 'coach' or 'student'.
  final String role;
  final String text;
  final DateTime at;

  /// How a spoken answer was delivered; null for typed turns.
  final SpokenAnswer? voice;

  bool get fromCoach => role == 'coach';

  Map<String, dynamic> toJson() => {
        'role': role,
        'text': text,
        'at': at.toIso8601String(),
        if (voice != null) 'voice': voice!.toJson(),
      };
  factory CoachTurn.fromJson(Map<String, dynamic> j) => CoachTurn(
      j['role'] as String, j['text'] as String, DateTime.parse(j['at'] as String),
      voice: j['voice'] == null
          ? null
          : SpokenAnswer.fromJson((j['voice'] as Map).cast()));
}

/// Timing of a spoken answer, measured on the device. The recording itself
/// is never kept: only the transcript and these numbers.
class SpokenAnswer {
  const SpokenAnswer({
    required this.transcript,
    required this.seconds,
    required this.longPauses,
  });

  /// What the speech recogniser heard, before the student edited it.
  final String transcript;
  final double seconds;

  /// Gaps of more than two seconds between recognised words.
  final int longPauses;

  Map<String, dynamic> toJson() =>
      {'transcript': transcript, 'seconds': seconds, 'longPauses': longPauses};
  factory SpokenAnswer.fromJson(Map<String, dynamic> j) => SpokenAnswer(
      transcript: j['transcript'] as String? ?? '',
      seconds: (j['seconds'] as num?)?.toDouble() ?? 0,
      longPauses: (j['longPauses'] as num?)?.toInt() ?? 0);
}

class InterviewScore {
  const InterviewScore(this.dimension, this.score, this.comment);
  final String dimension;

  /// 1–5.
  final int score;
  final String comment;

  Map<String, dynamic> toJson() =>
      {'dimension': dimension, 'score': score, 'comment': comment};
  factory InterviewScore.fromJson(Map<String, dynamic> j) => InterviewScore(
      j['dimension'] as String? ?? '',
      ((j['score'] as num?) ?? 1).toInt().clamp(1, 5),
      j['comment'] as String? ?? '');
}

/// The scorecard given at the end of a mock interview.
class InterviewFeedback {
  const InterviewFeedback({
    required this.overall,
    required this.summary,
    required this.scores,
    required this.strengths,
    required this.improvements,
    required this.strongerAnswer,
    required this.automated,
    this.boardNotes = const [],
  });

  /// 1–5.
  final int overall;
  final String summary;
  final List<InterviewScore> scores;
  final List<String> strengths;
  final List<String> improvements;
  final String strongerAnswer;

  /// True when produced by the offline rule-based coach.
  final bool automated;

  /// Comments from each board member (Boardroom Challenge only).
  final List<BoardNote> boardNotes;

  bool get isBoardroom =>
      scores.any((s) => boardroomWeights.containsKey(s.dimension));

  /// Weighted decision-quality score from 0 to 100 (Boardroom Challenge).
  int? get decisionQuality {
    if (!isBoardroom) return null;
    var total = 0.0, weight = 0.0;
    for (final s in scores) {
      final w = boardroomWeights[s.dimension];
      if (w == null) continue;
      total += w * (s.score - 1) / 4;
      weight += w;
    }
    return weight == 0 ? null : (100 * total / weight).round();
  }

  /// Builds the scorecard from the board's assessment returned by the
  /// coach server (see BOARDROOM_SCHEMA in coach_server/prompts.mjs).
  factory InterviewFeedback.fromBoardroomJson(Map<String, dynamic> j) {
    final scores = [
      for (final e in (j['scores'] as List? ?? const []))
        InterviewScore.fromJson((e as Map).cast())
    ];
    var total = 0.0, weight = 0.0;
    for (final s in scores) {
      final w = boardroomWeights[s.dimension] ?? 0;
      total += w * s.score;
      weight += w;
    }
    return InterviewFeedback(
      overall: weight == 0 ? 1 : (total / weight).round().clamp(1, 5),
      summary: j['summary'] as String? ?? '',
      scores: scores,
      strengths: [for (final e in (j['strengths'] as List? ?? const [])) '$e'],
      improvements: [
        for (final e in (j['improvements'] as List? ?? const [])) '$e'
      ],
      strongerAnswer: j['nextMove'] as String? ?? '',
      automated: false,
      boardNotes: [
        for (final e in (j['boardNotes'] as List? ?? const []))
          BoardNote.fromJson((e as Map).cast())
      ],
    );
  }

  Map<String, dynamic> toJson() => {
        'overall': overall,
        'summary': summary,
        'scores': scores.map((e) => e.toJson()).toList(),
        'strengths': strengths,
        'improvements': improvements,
        'strongerAnswer': strongerAnswer,
        'automated': automated,
        if (boardNotes.isNotEmpty)
          'boardNotes': boardNotes.map((e) => e.toJson()).toList(),
      };

  factory InterviewFeedback.fromJson(Map<String, dynamic> j,
          {bool? automated}) =>
      InterviewFeedback(
        overall: ((j['overall'] as num?) ?? 1).toInt().clamp(1, 5),
        summary: j['summary'] as String? ?? '',
        scores: [
          for (final e in (j['scores'] as List? ?? const []))
            InterviewScore.fromJson((e as Map).cast())
        ],
        strengths: [
          for (final e in (j['strengths'] as List? ?? const [])) '$e'
        ],
        improvements: [
          for (final e in (j['improvements'] as List? ?? const [])) '$e'
        ],
        strongerAnswer: j['strongerAnswer'] as String? ?? '',
        automated: automated ?? j['automated'] as bool? ?? false,
        boardNotes: [
          for (final e in (j['boardNotes'] as List? ?? const []))
            BoardNote.fromJson((e as Map).cast())
        ],
      );
}

/// One conversation with the coach about one simulation attempt.
class CoachThread {
  CoachThread({
    required this.id,
    required this.sessionId,
    required this.ownerId,
    required this.mode,
    required this.createdAt,
    List<CoachTurn>? turns,
    this.feedback,
    this.usedAi = false,
  }) : turns = turns ?? [];

  final String id;
  final String sessionId;
  String ownerId;
  final CoachMode mode;
  final DateTime createdAt;
  final List<CoachTurn> turns;
  InterviewFeedback? feedback;

  /// Whether any reply came from the AI coach (rather than the offline one).
  bool usedAi;

  int get studentTurns => turns.where((t) => !t.fromCoach).length;
  DateTime get updatedAt => turns.isEmpty ? createdAt : turns.last.at;

  Map<String, dynamic> toJson() => {
        'id': id,
        'sessionId': sessionId,
        'ownerId': ownerId,
        'mode': mode.name,
        'createdAt': createdAt.toIso8601String(),
        'turns': turns.map((e) => e.toJson()).toList(),
        'feedback': feedback?.toJson(),
        'usedAi': usedAi,
      };

  factory CoachThread.fromJson(Map<String, dynamic> j) => CoachThread(
        id: j['id'] as String,
        sessionId: j['sessionId'] as String,
        ownerId: j['ownerId'] as String? ?? '',
        mode: CoachMode.values.byName(j['mode'] as String),
        createdAt: DateTime.parse(j['createdAt'] as String),
        turns: [
          for (final e in (j['turns'] as List? ?? const []))
            CoachTurn.fromJson((e as Map).cast())
        ],
        feedback: j['feedback'] == null
            ? null
            : InterviewFeedback.fromJson((j['feedback'] as Map).cast()),
        usedAi: j['usedAi'] as bool? ?? false,
      );

  static CoachThread start(String sessionId, String ownerId, CoachMode mode) =>
      CoachThread(
          id: newId('coach'),
          sessionId: sessionId,
          ownerId: ownerId,
          mode: mode,
          createdAt: DateTime.now());
}

/// What the coach knows about an attempt.
///
/// [record] is the full written case record sent to the AI coach. The
/// offline coach uses the short scripted prompts instead.
class CoachCase {
  const CoachCase({
    required this.title,
    required this.record,
    required this.debriefOpening,
    required this.debriefQuestions,
    required this.interviewOpening,
    required this.interviewQuestions,
    required this.takeaways,
    this.boardroomOpening = '',
    this.boardroomQuestions = const [],
  });

  final String title;
  final String record;
  final String debriefOpening;
  final List<String> debriefQuestions;
  final String interviewOpening;
  final List<String> interviewQuestions;
  final List<String> takeaways;

  /// Scripted board questions for the offline Boardroom Challenge.
  final String boardroomOpening;
  final List<String> boardroomQuestions;
}

class CoachException implements Exception {
  CoachException(this.message, {this.offlineHelps = true});
  final String message;

  /// Whether switching to the offline coach is a sensible way forward.
  final bool offlineHelps;
  @override
  String toString() => message;
}

/// Where the AI coach server is, and the class access code if it needs one.
class CoachServerConfig {
  const CoachServerConfig({this.url = '', this.accessCode = ''});
  final String url;
  final String accessCode;

  bool get isSet => url.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {'url': url, 'accessCode': accessCode};
  factory CoachServerConfig.fromJson(Map<String, dynamic> j) =>
      CoachServerConfig(
          url: j['url'] as String? ?? '',
          accessCode: j['accessCode'] as String? ?? '');
}

abstract class CoachBackend {
  bool get isAi;
  Future<String> reply(CoachMode mode, CoachCase c, List<CoachTurn> turns);
  Future<InterviewFeedback> feedback(
      CoachMode mode, CoachCase c, List<CoachTurn> turns);
}

/// Calls the coach server in `coach_server/`, which holds the Anthropic
/// API key and calls Claude.
class RemoteCoach implements CoachBackend {
  RemoteCoach(this.config, {http.Client? client})
      : _client = client ?? http.Client();
  final CoachServerConfig config;
  final http.Client _client;

  @override
  bool get isAi => true;

  Uri _uri(String path) {
    final base = config.url.trim().replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$base$path');
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body,
      {Duration timeout = const Duration(seconds: 90)}) async {
    final http.Response res;
    try {
      res = await _client
          .post(_uri(path),
              headers: {
                'content-type': 'application/json',
                if (config.accessCode.isNotEmpty)
                  'x-coach-access-code': config.accessCode,
              },
              body: jsonEncode(body))
          .timeout(timeout);
    } catch (_) {
      throw CoachException('Could not reach the AI coach. Check your '
          'connection, or continue with the offline coach.');
    }
    Map<String, dynamic>? j;
    try {
      j = (jsonDecode(utf8.decode(res.bodyBytes)) as Map).cast();
    } catch (_) {}
    // The Netlify coach streams its answer after a 200 status line, so it
    // reports errors in the body as { error, status }.
    if (res.statusCode != 200 || j == null || j['error'] != null) {
      final msg = j?['error'] as String?;
      final status = (j?['status'] as num?)?.toInt() ?? res.statusCode;
      throw CoachException(
          msg ?? 'The AI coach returned an error ($status).',
          offlineHelps: status != 400 && status != 413);
    }
    return j;
  }

  /// POSTs [body] to a coach server [path] and returns the JSON reply.
  Future<Map<String, dynamic>> postJson(String path, Map<String, dynamic> body) =>
      _post(path, body);

  List<Map<String, String>> _turns(List<CoachTurn> turns) =>
      [for (final t in turns) {'role': t.role, 'text': t.text}];

  @override
  Future<String> reply(
      CoachMode mode, CoachCase c, List<CoachTurn> turns) async {
    final j = await _post('/v1/coach', {
      'mode': mode.name,
      'caseContext': c.record,
      'turns': _turns(turns),
    });
    return (j['reply'] as String? ?? '').trim();
  }

  @override
  Future<InterviewFeedback> feedback(
      CoachMode mode, CoachCase c, List<CoachTurn> turns) async {
    final board = mode == CoachMode.boardroom;
    final j = await _post('/v1/coach/feedback', {
      'mode': board ? 'boardroom' : 'interview',
      'caseContext': c.record,
      'turns': _turns(turns),
    }, timeout: const Duration(seconds: 150));
    final fb = (j['feedback'] as Map).cast<String, dynamic>();
    return board
        ? InterviewFeedback.fromBoardroomJson(fb)
        : InterviewFeedback.fromJson(fb, automated: false);
  }

  /// Sends one turn to the practice coach agent.
  Future<Map<String, dynamic>> agent(
      Map<String, dynamic> learner, List<CoachTurn> turns) =>
      _post('/v1/agent', {'learner': learner, 'turns': _turns(turns)},
          timeout: const Duration(seconds: 180));

  /// Checks the server is up. Returns the model name it uses.
  Future<String> check() async {
    final http.Response res;
    try {
      res = await _client
          .get(_uri('/health'))
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      throw CoachException('Could not reach ${config.url}.');
    }
    if (res.statusCode != 200) {
      throw CoachException('The server answered with an error '
          '(${res.statusCode}). Check the address.');
    }
    final Map<String, dynamic> j;
    try {
      j = (jsonDecode(res.body) as Map).cast<String, dynamic>();
    } catch (_) {
      throw CoachException('${config.url} is not a coach server. '
          'Check the address.');
    }
    if (j['ok'] == false) {
      throw CoachException(j['error'] as String? ??
          'The coach server is not set up yet.');
    }
    return j['model'] as String? ?? 'unknown model';
  }
}

/// A rule-based coach that works with no server. It asks scripted,
/// case-specific questions and gives a heuristic interview scorecard.
class OfflineCoach implements CoachBackend {
  const OfflineCoach();

  @override
  bool get isAi => false;

  static final _digits = RegExp(r'\d');

  static int _words(String s) =>
      s.trim().isEmpty ? 0 : s.trim().split(RegExp(r'\s+')).length;

  static String _nudge(String answer) {
    final w = _words(answer);
    if (w < 12) {
      return 'Say a little more next time: the reason behind an answer is '
          'what an interviewer is listening for.';
    }
    if (!_digits.hasMatch(answer)) {
      return 'That reasoning is clear. Try to anchor it with a number from '
          'your results, even a rough one.';
    }
    return 'Good, that is specific and backed by a number.';
  }

  @override
  Future<String> reply(
      CoachMode mode, CoachCase c, List<CoachTurn> turns) async {
    final answers = turns.where((t) => !t.fromCoach).toList();
    final debrief = mode == CoachMode.debrief;
    final board = mode == CoachMode.boardroom;
    if (answers.isEmpty) {
      return debrief
          ? c.debriefOpening
          : board
              ? c.boardroomOpening
              : c.interviewOpening;
    }
    final questions = debrief
        ? c.debriefQuestions
        : board
            ? c.boardroomQuestions
            : c.interviewQuestions;
    final i = answers.length - 1;
    final wrapUp =
        RegExp(r'wrap (it )?up', caseSensitive: false).hasMatch(answers.last.text);
    if (i < questions.length && !(debrief && wrapUp)) {
      // An interviewer does not coach mid-interview.
      return debrief
          ? '${_nudge(answers.last.text)}\n\n${questions[i]}'
          : questions[i];
    }
    if (debrief) {
      return 'Thanks, that is a good debrief. Three takeaways to carry into '
          'an interview answer:\n\n'
          '${c.takeaways.map((t) => '• $t').join('\n')}\n\n'
          'You can start a mock interview on this case to practise saying '
          'them out loud.';
    }
    if (board) {
      return 'CEO Vikram Desai: Thank you. The board has what it needs. End '
          "the session to see the board's assessment.";
    }
    return 'Thank you, that is all the time we have. End the interview to '
        'see your feedback.';
  }

  @override
  Future<InterviewFeedback> feedback(
      CoachMode mode, CoachCase c, List<CoachTurn> turns) async {
    final answers =
        turns.where((t) => !t.fromCoach).map((t) => t.text).toList();
    if (answers.isEmpty) {
      throw CoachException(
          mode == CoachMode.boardroom
              ? 'Answer at least one board question first.'
              : 'Answer at least one interview question first.',
          offlineHelps: false);
    }
    if (mode == CoachMode.boardroom) return _boardroomFeedback(c, answers);
    final all = answers.join('\n').toLowerCase();
    final words = answers.map(_words).fold<int>(0, (a, b) => a + b);
    final avg = words / answers.length;
    int count(RegExp r) => r.allMatches(all).length;

    final structureHits = count(RegExp(
        r'\b(first|second|third|finally|three|two buckets|framework|break (it|this) down|on one hand|then)\b'));
    final numberHits = count(RegExp(r'\d[\d,.]*\s*(%|l\b|lakh|cr|k\b|units|days)?'));
    final judgementHits = count(RegExp(
        r'\b(risk|trade-?off|assum\w*|because|however|downside|mitigat\w*|next step\w*|depends)\b'));
    final recommends = RegExp(r'\b(recommend|i would|we should|my answer)\b')
        .hasMatch(all);

    int band(int hits, int good, int great) =>
        hits >= great ? 5 : hits >= good ? 4 : hits >= 1 ? 3 : 2;
    final structure = band(structureHits, 2, 4);
    final quant = band(numberHits, 3, 6);
    final judgement = band(judgementHits, 2, 4);
    final communication = (avg < 15
            ? 2
            : avg > 180
                ? 3
                : recommends
                    ? 4
                    : 3) +
        (recommends && avg >= 30 && avg <= 140 ? 1 : 0);
    final scores = [
      InterviewScore('Structure', structure,
          structureHits == 0
              ? 'No explicit structure was visible. Lay out two or three '
                  'buckets before diving in.'
              : 'You signposted your approach ($structureHits markers).'),
      InterviewScore('Quantitative reasoning', quant,
          numberHits == 0
              ? 'No numbers were used. Quantify at least one driver.'
              : 'You used $numberHits figures.'),
      InterviewScore('Business judgement', judgement,
          judgementHits == 0
              ? 'Name the trade-offs, risks and assumptions behind your view.'
              : 'You discussed assumptions, risks or trade-offs.'),
      InterviewScore('Communication', communication.clamp(1, 5),
          recommends
              ? 'You stated a recommendation.'
              : 'Lead with a clear recommendation ("I would…").'),
    ];
    final overall = (scores.map((s) => s.score).reduce((a, b) => a + b) /
            scores.length)
        .round();
    return InterviewFeedback(
      overall: overall,
      summary: 'This is an automated estimate from simple checks on '
          '${answers.length} answers (about ${avg.round()} words each). '
          'Connect the AI coach for a detailed assessment.',
      scores: scores,
      strengths: [
        for (final s in scores.where((s) => s.score >= 4))
          '${s.dimension}: ${s.comment}'
      ],
      improvements: [
        for (final s in scores.where((s) => s.score <= 3))
          '${s.dimension}: ${s.comment}'
      ],
      strongerAnswer: c.takeaways.join(' '),
      automated: true,
    );
  }

  /// Heuristic board assessment: checks whether each answer engaged with
  /// the function the question came from, used numbers and named risks.
  InterviewFeedback _boardroomFeedback(CoachCase c, List<String> answers) {
    final all = answers.join('\n').toLowerCase();
    int count(String pattern) => RegExp(pattern).allMatches(all).length;
    int band(int hits) => hits >= 4 ? 5 : hits >= 2 ? 4 : hits >= 1 ? 3 : 2;
    final numbers = count(r'\d[\d,.]*\s*(%|l\b|lakh|cr|k\b|units|days)?');
    final scores = [
      InterviewScore('Financial performance',
          band(count(r'\b(cash|margin|profit|cost|debt|working capital|roi|return)\b') + (numbers > 2 ? 1 : 0)),
          'Counts how often you tied your answers to cash, margin and cost.'),
      InterviewScore('Market performance',
          band(count(r'\b(customer|price|pricing|share|demand|competitor|segment)\b')),
          'Counts references to customers, pricing, demand and competitors.'),
      InterviewScore('Operational efficiency',
          band(count(r'\b(capacity|inventory|stock|supplier|production|lead time|quality)\b')),
          'Counts references to capacity, inventory and suppliers.'),
      InterviewScore('Strategic decision-making',
          band(count(r'\b(trade-?off|because|so that|therefore|long[- ]term|priorit\w*|instead)\b')),
          'Counts explicit reasoning and trade-offs.'),
      InterviewScore('Risk management',
          band(count(r'\b(risk|downside|hedge|buffer|mitigat\w*|contingency|if .* then)\b')),
          'Counts risks you named and how you would limit them.'),
    ];
    final fb = InterviewFeedback(
      overall: 1,
      summary: 'This is an automated estimate from simple checks on your '
          '${answers.length} answers to the board. Connect the AI coach for '
          'an assessment that reads your decisions and results.',
      scores: scores,
      strengths: [
        for (final s in scores.where((s) => s.score >= 4)) s.dimension
      ],
      improvements: [
        for (final s in scores.where((s) => s.score <= 2))
          '${s.dimension}: the board heard little about this.'
      ],
      strongerAnswer: c.takeaways.join(' '),
      automated: true,
    );
    var total = 0.0;
    for (final s in scores) {
      total += boardroomWeights[s.dimension]! * s.score;
    }
    return InterviewFeedback(
      overall: total.round().clamp(1, 5),
      summary: fb.summary,
      scores: fb.scores,
      strengths: fb.strengths,
      improvements: fb.improvements,
      strongerAnswer: fb.strongerAnswer,
      automated: true,
    );
  }
}
