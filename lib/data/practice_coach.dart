import 'coach.dart';
import 'practice_case.dart';

/// The practice coach: an agent that works across all of a student's
/// attempts. The AI version runs on the coach server (`/v1/agent`), where
/// Claude decides which of the student's data to read and which actions to
/// take. Actions are only ever shown as cards; nothing in the app changes
/// until the student taps one.

class PlanStep {
  const PlanStep({
    required this.kind,
    this.scenarioId,
    this.attemptId,
    this.conceptId,
    this.why = '',
  });

  /// simulation, drill, mock_interview or boardroom.
  final String kind;
  final String? scenarioId;
  final String? attemptId;
  final String? conceptId;
  final String why;

  Map<String, dynamic> toJson() => {
        'kind': kind,
        'scenarioId': scenarioId,
        'attemptId': attemptId,
        'conceptId': conceptId,
        'why': why,
      };
  factory PlanStep.fromJson(Map<String, dynamic> j) => PlanStep(
        kind: j['kind'] as String? ?? 'simulation',
        scenarioId: j['scenarioId'] as String?,
        attemptId: j['attemptId'] as String?,
        conceptId: j['conceptId'] as String?,
        why: j['why'] as String? ?? '',
      );
}

/// Something the agent did in a reply, shown to the student as a card.
class AgentAction {
  const AgentAction({
    required this.type,
    this.title = '',
    this.summary = '',
    this.steps = const [],
    this.scenarioId,
    this.reason = '',
    this.conceptId,
    this.question = '',
    this.score,
    this.feedback = '',
    this.caseData = const {},
  });

  /// plan, open_simulation, drill_score or practice_case.
  final String type;

  // plan
  final String title;
  final String summary;
  final List<PlanStep> steps;

  // open_simulation
  final String? scenarioId;
  final String reason;

  // drill_score
  final String? conceptId;
  final String question;
  final int? score;
  final String feedback;

  // practice_case: the case as the agent wrote it (scenarioId, title,
  // company, market, setting, twist, difficulty, conceptId, reason).
  final Map<String, dynamic> caseData;

  Map<String, dynamic> toJson() => {
        ...caseData,
        'type': type,
        if (title.isNotEmpty) 'title': title,
        if (summary.isNotEmpty) 'summary': summary,
        if (steps.isNotEmpty) 'steps': steps.map((e) => e.toJson()).toList(),
        if (scenarioId != null) 'scenarioId': scenarioId,
        if (reason.isNotEmpty) 'reason': reason,
        if (conceptId != null) 'conceptId': conceptId,
        if (question.isNotEmpty) 'question': question,
        if (score != null) 'score': score,
        if (feedback.isNotEmpty) 'feedback': feedback,
      };

  factory AgentAction.fromJson(Map<String, dynamic> j) => AgentAction(
        type: j['type'] as String? ?? '',
        title: j['title'] as String? ?? '',
        summary: j['summary'] as String? ?? '',
        steps: [
          for (final e in (j['steps'] as List? ?? const []))
            PlanStep.fromJson((e as Map).cast())
        ],
        scenarioId: j['scenarioId'] as String?,
        reason: j['reason'] as String? ?? '',
        conceptId: j['conceptId'] as String?,
        question: j['question'] as String? ?? '',
        score: (j['score'] as num?)?.toInt().clamp(1, 5),
        feedback: j['feedback'] as String? ?? '',
        caseData: j['type'] == 'practice_case'
            ? {
                for (final k in const [
                  'scenarioId', 'title', 'company', 'market', 'setting',
                  'twist', 'difficulty', 'conceptId', 'reason'
                ])
                  if (j[k] != null) k: j[k]
              }
            : const {},
      );

  /// A one-line note added to the conversation sent back to the agent, so
  /// it remembers what it showed in earlier turns.
  String get note => switch (type) {
        'plan' => '[Shown: practice plan "$title" with ${steps.length} steps]',
        'open_simulation' => '[Shown: button to open simulation $scenarioId]',
        'drill_score' => '[Recorded drill score $score/5 for $conceptId]',
        'practice_case' =>
          '[Shown: practice case "${caseData['title']}" on ${caseData['scenarioId']} (${caseData['difficulty']})]',
        _ => '',
      };
}

class AgentTurn {
  AgentTurn(this.role, this.text, this.at,
      {this.actions = const [], this.looked = const [], this.ai = false});

  /// 'coach' or 'student'.
  final String role;
  final String text;
  final DateTime at;
  final List<AgentAction> actions;

  /// The tools the agent used for this reply.
  final List<String> looked;

  /// Whether the reply came from the AI agent.
  final bool ai;

  bool get fromCoach => role == 'coach';

  Map<String, dynamic> toJson() => {
        'role': role,
        'text': text,
        'at': at.toIso8601String(),
        if (actions.isNotEmpty)
          'actions': actions.map((e) => e.toJson()).toList(),
        if (looked.isNotEmpty) 'looked': looked,
        if (ai) 'ai': true,
      };
  factory AgentTurn.fromJson(Map<String, dynamic> j) => AgentTurn(
        j['role'] as String,
        j['text'] as String? ?? '',
        DateTime.parse(j['at'] as String),
        actions: [
          for (final e in (j['actions'] as List? ?? const []))
            AgentAction.fromJson((e as Map).cast())
        ],
        looked: [for (final e in (j['looked'] as List? ?? const [])) '$e'],
        ai: j['ai'] as bool? ?? false,
      );

  /// The turn as the coach server expects it.
  CoachTurn toCoachTurn() {
    final notes = actions.map((a) => a.note).where((n) => n.isNotEmpty);
    return CoachTurn(
        role, [text, ...notes].where((x) => x.isNotEmpty).join('\n'), at);
  }
}

class DrillScore {
  const DrillScore({
    required this.conceptId,
    required this.question,
    required this.score,
    required this.feedback,
    required this.at,
    required this.ai,
  });
  final String conceptId;
  final String question;

  /// 1–5, practice feedback rather than a grade.
  final int score;
  final String feedback;
  final DateTime at;
  final bool ai;

  Map<String, dynamic> toJson() => {
        'conceptId': conceptId,
        'question': question,
        'score': score,
        'feedback': feedback,
        'at': at.toIso8601String(),
        'ai': ai,
      };
  factory DrillScore.fromJson(Map<String, dynamic> j) => DrillScore(
        conceptId: j['conceptId'] as String? ?? '',
        question: j['question'] as String? ?? '',
        score: ((j['score'] as num?) ?? 1).toInt().clamp(1, 5),
        feedback: j['feedback'] as String? ?? '',
        at: DateTime.parse(j['at'] as String),
        ai: j['ai'] as bool? ?? false,
      );
}

class SavedPlan {
  const SavedPlan(
      {required this.title,
      required this.summary,
      required this.steps,
      required this.savedAt,
      this.done = const {}});
  final String title;
  final String summary;
  final List<PlanStep> steps;
  final DateTime savedAt;

  /// Indexes of steps the student has ticked off.
  final Set<int> done;

  SavedPlan copyWith({Set<int>? done}) => SavedPlan(
      title: title,
      summary: summary,
      steps: steps,
      savedAt: savedAt,
      done: done ?? this.done);

  Map<String, dynamic> toJson() => {
        'title': title,
        'summary': summary,
        'steps': steps.map((e) => e.toJson()).toList(),
        'savedAt': savedAt.toIso8601String(),
        'done': done.toList(),
      };
  factory SavedPlan.fromJson(Map<String, dynamic> j) => SavedPlan(
        title: j['title'] as String? ?? 'Practice plan',
        summary: j['summary'] as String? ?? '',
        steps: [
          for (final e in (j['steps'] as List? ?? const []))
            PlanStep.fromJson((e as Map).cast())
        ],
        savedAt: DateTime.parse(j['savedAt'] as String),
        done: {for (final e in (j['done'] as List? ?? const [])) (e as num).toInt()},
      );
}

/// One account's practice coach conversation, saved plan and drill scores.
class PracticeCoachState {
  PracticeCoachState(
      {required this.ownerId,
      List<AgentTurn>? turns,
      this.plan,
      List<DrillScore>? drills,
      List<PracticeCase>? cases})
      : turns = turns ?? [],
        drills = drills ?? [],
        cases = cases ?? [];
  final String ownerId;
  final List<AgentTurn> turns;
  SavedPlan? plan;
  final List<DrillScore> drills;

  /// Practice cases the coach wrote that the student saved or started.
  final List<PracticeCase> cases;

  Map<String, dynamic> toJson() => {
        'ownerId': ownerId,
        'turns': turns.map((e) => e.toJson()).toList(),
        'plan': plan?.toJson(),
        'drills': drills.map((e) => e.toJson()).toList(),
        'cases': cases.map((e) => e.toJson()).toList(),
      };
  factory PracticeCoachState.fromJson(Map<String, dynamic> j) =>
      PracticeCoachState(
        ownerId: j['ownerId'] as String? ?? '',
        turns: [
          for (final e in (j['turns'] as List? ?? const []))
            AgentTurn.fromJson((e as Map).cast())
        ],
        plan: j['plan'] == null
            ? null
            : SavedPlan.fromJson((j['plan'] as Map).cast()),
        drills: [
          for (final e in (j['drills'] as List? ?? const []))
            DrillScore.fromJson((e as Map).cast())
        ],
        cases: [
          for (final e in (j['cases'] as List? ?? const []))
            PracticeCase.fromJson((e as Map).cast())
        ],
      );
}

class AgentReply {
  const AgentReply(this.text, this.actions, this.looked, {required this.ai});
  final String text;
  final List<AgentAction> actions;
  final List<String> looked;
  final bool ai;
}

abstract class PracticeCoachBackend {
  bool get isAi;

  /// [learner] is the snapshot built by `learnerSnapshot` in
  /// lib/ui/agent_snapshot.dart.
  Future<AgentReply> respond(
      Map<String, dynamic> learner, List<AgentTurn> turns);
}

class RemotePracticeCoach implements PracticeCoachBackend {
  RemotePracticeCoach(this.coach);
  final RemoteCoach coach;

  @override
  bool get isAi => true;

  @override
  Future<AgentReply> respond(
      Map<String, dynamic> learner, List<AgentTurn> turns) async {
    final j = await coach.agent(
        learner, [for (final t in turns) t.toCoachTurn()]);
    return AgentReply(
      (j['reply'] as String? ?? '').trim(),
      [
        for (final e in (j['actions'] as List? ?? const []))
          AgentAction.fromJson((e as Map).cast())
      ],
      [for (final e in (j['looked'] as List? ?? const [])) '$e'],
      ai: true,
    );
  }
}

/// A rule-based practice coach that needs no server. It reads the same
/// snapshot as the AI agent and follows fixed rules: plan from weak
/// concepts and unfinished subjects, drill on the weakest concept, and
/// score a drill answer with simple checks.
class OfflinePracticeCoach implements PracticeCoachBackend {
  const OfflinePracticeCoach();

  @override
  bool get isAi => false;

  static List<Map<String, dynamic>> _list(Map<String, dynamic> j, String k) =>
      [for (final e in (j[k] as List? ?? const [])) (e as Map).cast()];

  @override
  Future<AgentReply> respond(
      Map<String, dynamic> learner, List<AgentTurn> turns) async {
    final last = turns.isEmpty ? null : turns.last;
    final said = last != null && !last.fromCoach ? last.text.toLowerCase() : '';
    final prevCoach = turns.length >= 2 ? turns[turns.length - 2] : null;
    final drillPending = prevCoach != null &&
        prevCoach.fromCoach &&
        prevCoach.text.startsWith('Drill:') &&
        said.isNotEmpty;

    if (drillPending) return _scoreDrill(learner, prevCoach, last!.text);
    if (said.contains('drill') || said.contains('quiz') || said.contains('test me')) {
      return _drill(learner);
    }
    if (said.contains('case') || said.contains('more practice') ||
        said.contains('new simulation') || said.contains('something new')) {
      return _case(learner);
    }
    if (said.contains('explain') || said.contains('last attempt')) {
      return _explainLast(learner);
    }
    if (said.contains('next') || said.contains('which simulation')) {
      return _next(learner);
    }
    return _plan(learner, greeting: turns.isEmpty);
  }

  Map<String, dynamic>? _weakest(Map<String, dynamic> learner) {
    final concepts = _list(learner, 'concepts');
    final weak = _list(learner, 'weakConcepts');
    if (weak.isNotEmpty) {
      final id = weak.first['id'];
      return concepts.firstWhere((c) => c['id'] == id,
          orElse: () => weak.first);
    }
    final notStarted =
        concepts.where((c) => c['status'] == 'notStarted').toList();
    return notStarted.isNotEmpty
        ? notStarted.first
        : concepts.isEmpty
            ? null
            : concepts.first;
  }

  List<Map<String, dynamic>> _openSims(Map<String, dynamic> learner) {
    final sims = _list(learner, 'simulations');
    final open = sims.where((s) => (s['attempts'] as num? ?? 0) == 0).toList();
    final interests = [
      for (final e in ((learner['profile'] as Map?)?['subjects'] as List? ??
          const []))
        '$e'
    ];
    open.sort((a, b) => (interests.contains(b['subject']) ? 1 : 0)
        .compareTo(interests.contains(a['subject']) ? 1 : 0));
    return open;
  }

  AgentReply _plan(Map<String, dynamic> learner, {required bool greeting}) {
    final progress = (learner['progress'] as Map?)?.cast<String, dynamic>() ?? {};
    final attempts = _list(learner, 'attempts');
    final finished =
        attempts
        .where((a) => a['status'] == 'completed' || a['status'] == 'debrief')
        .toList();
    final weak = _weakest(learner);
    final open = _openSims(learner);
    final steps = <PlanStep>[
      if (weak != null)
        PlanStep(
            kind: 'drill',
            conceptId: weak['id'] as String?,
            why: 'The app flags ${weak['name'] ?? 'this concept'} as one to '
                'practise.'),
      for (final s in open.take(2))
        PlanStep(
            kind: 'simulation',
            scenarioId: s['id'] as String?,
            why: 'You have not tried ${s['title']} yet.'),
      if (finished.isNotEmpty)
        PlanStep(
            kind: 'boardroom',
            attemptId: finished.first['id'] as String?,
            why: 'Defend your decisions in ${finished.first['title']} in '
                'front of the board.'),
    ];
    final opening = greeting
        ? (attempts.isEmpty
            ? "Hi! I'm your practice coach. You haven't run a simulation "
                'yet, so here is a short plan to get started.'
            : "Hi! I'm your practice coach. Your progress index is "
                '${progress['index'] ?? 0}/100 across ${finished.length} '
                'finished simulations. Here is a plan for what to practise '
                'next.')
        : 'Here is a practice plan based on your data.';
    return AgentReply(
      '$opening\n\nYou can ask me to drill you on a concept or to suggest '
      'your next simulation. (Offline coach: these are fixed rules. Connect '
      'the AI coach in Settings for a coach that reads your attempts.)',
      [
        if (steps.isNotEmpty)
          AgentAction(
              type: 'plan',
              title: 'Your next practice steps',
              summary: 'Built from your weak concepts and the simulations '
                  'you have not done yet.',
              steps: steps),
      ],
      const ['get_learner_overview', 'get_concept_mastery', 'list_simulations'],
      ai: false,
    );
  }

  AgentReply _explainLast(Map<String, dynamic> learner) {
    final attempts = _list(learner, 'attempts');
    if (attempts.isEmpty) {
      return AgentReply(
        "You haven't run a simulation yet, so there is no attempt to "
        'explain. Start one from Discover and ask me again afterwards.',
        const [],
        const ['list_attempts'],
        ai: false,
      );
    }
    final a = attempts.first;
    final result = '${a['result'] ?? ''}'.trim();
    return AgentReply(
      'Your most recent attempt was ${a['title']} (${a['date'] ?? ''}, '
      '${a['rounds'] ?? 0} rounds, ${a['conditions'] ?? 'standard'} '
      'conditions).'
      '${result.isEmpty ? '' : '\n\nWhat changed: $result.'}'
      '\n\nOpen it under Progress to read the round-by-round debrief, or '
      'face the Boardroom to defend your choices. (Offline coach: the AI '
      'coach explains why each number moved.)',
      [
        if (a['status'] == 'completed' || a['status'] == 'debrief')
          AgentAction(
              type: 'plan',
              title: 'Review this attempt',
              summary: 'Defend your decisions in front of the board.',
              steps: [
                PlanStep(
                    kind: 'boardroom',
                    attemptId: a['id'] as String?,
                    why: 'Explaining your reasoning out loud is the fastest '
                        'way to find its gaps.'),
              ]),
      ],
      const ['list_attempts', 'get_attempt'],
      ai: false,
    );
  }

  AgentReply _next(Map<String, dynamic> learner) {
    final open = _openSims(learner);
    if (open.isEmpty) return _case(learner);
    final s = open.first;
    return AgentReply(
      'I suggest ${s['title']} next (${s['difficulty'] ?? ''}, '
      '${s['duration'] ?? ''}).',
      [
        AgentAction(
            type: 'open_simulation',
            scenarioId: s['id'] as String?,
            reason: 'A subject you have not practised yet.')
      ],
      const ['list_simulations'],
      ai: false,
    );
  }

  AgentReply _case(Map<String, dynamic> learner) {
    final sims = _list(learner, 'simulations');
    final existing = [
      for (final c in _list(learner, 'cases'))
        PracticeCase(
            id: '${c['id']}',
            scenarioId: '${c['scenarioId']}',
            title: '',
            company: '',
            market: '',
            setting: '',
            twist: '',
            difficulty: caseDifficultyFrom(c['difficulty'] as String?),
            createdAt: DateTime.now())
    ];
    final weak = _list(learner, 'weakConcepts');
    final now = DateTime.now();
    final c = offlinePracticeCase(
      sims: sims,
      cases: existing,
      id: 'case_${now.microsecondsSinceEpoch}',
      at: now,
      weakConceptId: weak.isEmpty ? null : weak.first['id'] as String?,
      conceptsBySim: {
        for (final s in sims)
          '${s['id']}': [for (final e in (s['concepts'] as List? ?? const [])) '$e']
      },
    );
    return AgentReply(
      'Here is a new practice case: ${c.company}, on the same model as the '
      'original simulation, at ${c.difficulty.label.toLowerCase()} '
      'difficulty. Start it when you are ready. (Offline coach: cases come '
      'from a fixed list. The AI coach writes a new one each time.)',
      [
        AgentAction(type: 'practice_case', title: c.title, caseData: {
          'scenarioId': c.scenarioId,
          'title': c.title,
          'company': c.company,
          'market': c.market,
          'setting': c.setting,
          'twist': c.twist,
          'difficulty': c.difficulty.name,
          if (c.conceptId != null) 'conceptId': c.conceptId,
          'reason': c.reason,
        })
      ],
      const ['list_simulations', 'get_concept_mastery', 'create_practice_case'],
      ai: false,
    );
  }

  AgentReply _drill(Map<String, dynamic> learner) {
    final c = _weakest(learner);
    if (c == null) {
      return const AgentReply(
          'I could not find a concept to drill yet. Run a simulation first.',
          [], ['get_concept_mastery'],
          ai: false);
    }
    return AgentReply(
      'Drill: ${c['name']}. In three or four sentences, explain what '
      '${c['name'].toString().toLowerCase()} means, how you would measure it, '
      'and one decision that changes it. Use a number in your answer.\n'
      '[concept:${c['id']}]',
      const [],
      const ['get_concept_mastery'],
      ai: false,
    );
  }

  AgentReply _scoreDrill(
      Map<String, dynamic> learner, AgentTurn question, String answer) {
    final m = RegExp(r'\[concept:([^\]]+)\]').firstMatch(question.text);
    final conceptId = m?.group(1) ?? '';
    final words =
        answer.trim().isEmpty ? 0 : answer.trim().split(RegExp(r'\s+')).length;
    final hasNumber = RegExp(r'\d').hasMatch(answer);
    final reasons = RegExp(r'\b(because|so|therefore|which means|trade-?off)\b',
            caseSensitive: false)
        .hasMatch(answer);
    final score = (1 +
            (words >= 15 ? 1 : 0) +
            (words >= 40 ? 1 : 0) +
            (hasNumber ? 1 : 0) +
            (reasons ? 1 : 0))
        .clamp(1, 5);
    final feedback = [
      if (words < 15) 'Say more: explain the mechanism, not just the term.',
      if (!hasNumber) 'Anchor it with a number.',
      if (!reasons) 'Link cause and effect ("because…", "which means…").',
      if (score >= 4) 'Clear and specific.',
    ].join(' ');
    return AgentReply(
      'Thanks. Automated score: $score/5. $feedback\n\nAsk for another '
      'drill, or for your next simulation.',
      [
        if (conceptId.isNotEmpty)
          AgentAction(
              type: 'drill_score',
              conceptId: conceptId,
              question: question.text
                  .replaceAll(RegExp(r'\n?\[concept:[^\]]+\]'), ''),
              score: score,
              feedback: feedback),
      ],
      const ['record_drill_score'],
      ai: false,
    );
  }
}
