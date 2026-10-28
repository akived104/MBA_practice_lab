import 'dart:math' as math;

import '../core/seeded_random.dart';
import 'engine.dart';

/// "The High-Performing but Difficult Team" — a qualitative leadership
/// simulation with modelled consequences.
///
/// The student takes over an analytics team whose star performer delivers
/// but undermines colleagues. Each week they choose how to respond and how
/// much time to spend coaching. Team indicators (0–100) move according to
/// stated rules drawn from organisational-behaviour research themes:
/// psychological safety, feedback, and motivating high performers. The
/// numbers are a teaching device; the debrief and rubric carry the weight.
class TeamEngine extends ScenarioEngine {
  static const id = 'difficult-team';

  static const keys = ['performance', 'safety', 'star', 'juniors'];

  /// Effects of each option: (performance, safety, star, juniors).
  static const effects = <int, Map<String, List<double>>>{
    1: {
      'listen': [0, 8, 3, 8],
      'observe': [0, 2, 0, 2],
      'act': [3, -6, -8, 2],
      'escalate': [-2, -4, -12, 0],
    },
    2: {
      'private': [2, 10, -3, 8],
      'public': [-2, -5, -15, 2],
      'ignore': [3, -12, 4, -12],
      'reassign': [-4, 3, -10, 3],
    },
    3: {
      'accept': [6, -3, 2, -8],
      'pair': [3, 6, 6, 10],
      'redistribute': [-3, 3, -5, 5],
      'extend': [-1, 4, 0, 4],
    },
    4: {
      'promote': [4, -2, 12, -4],
      'growth': [3, 5, 8, 6],
      'refuse': [-6, 0, -20, 2],
      'counter': [0, -2, 4, -3],
    },
  };

  static const roundOptions = <int, List<ChoiceOption>>{
    1: [
      ChoiceOption('listen', 'Listen first', 'One-to-ones with everyone'),
      ChoiceOption('observe', 'Observe', 'Watch how meetings run'),
      ChoiceOption('act', 'Set new rules', 'Announce norms on day one'),
      ChoiceOption('escalate', 'Escalate', 'Raise it with HR now'),
    ],
    2: [
      ChoiceOption('private', 'Private feedback',
          'Specific, behaviour-based, in private'),
      ChoiceOption('public', 'Correct publicly', 'Address it in the meeting'),
      ChoiceOption('ignore', 'Let it go', 'Results are what count'),
      ChoiceOption('reassign', 'Reassign', 'Take the star off client calls'),
    ],
    3: [
      ChoiceOption('accept', 'Let the star do it', 'Fastest path'),
      ChoiceOption('pair', 'Pair and mentor', 'Star coaches juniors'),
      ChoiceOption('redistribute', 'Split evenly', 'Everyone takes a part'),
      ChoiceOption('extend', 'Negotiate deadline', 'Ask for one more week'),
    ],
    4: [
      ChoiceOption('promote', 'Promote to lead', 'Manage the juniors'),
      ChoiceOption('growth', 'Expert path', 'Senior IC role with mentoring '
          'goals'),
      ChoiceOption('refuse', 'Decline', 'Not ready yet'),
      ChoiceOption('counter', 'Pay rise only', 'No change in role'),
    ],
  };

  @override
  String get scenarioId => id;
  @override
  String get version => '1.0.0';
  @override
  int get roundCount => 4;
  @override
  String get roundUnit => 'Week';
  @override
  String get predictionMetric => 'teamHealth';

  @override
  List<MetricDef> get metrics => const [
        MetricDef('teamHealth', 'Team health', MetricFormat.score,
            headline: true,
            description: 'Average of the four indicators.'),
        MetricDef('performance', 'Delivery performance', MetricFormat.score,
            headline: true),
        MetricDef('safety', 'Psychological safety', MetricFormat.score,
            headline: true,
            description: 'Whether people feel safe to speak up and make '
                'mistakes.'),
        MetricDef('star', 'Star performer engagement', MetricFormat.score,
            headline: true),
        MetricDef('juniors', 'Junior analysts\' engagement',
            MetricFormat.score,
            headline: true),
        MetricDef('attrition', 'Resignations', MetricFormat.number,
            higherIsBetter: false),
      ];

  @override
  List<String> get assumptions => const [
        'Four indicators on a 0–100 scale: delivery performance, '
            'psychological safety, the star\'s engagement and the juniors\' '
            'engagement.',
        'Each choice moves the indicators by a fixed amount stated in the '
            'debrief, with small random variation (±2, seeded).',
        'Some effects depend on earlier choices: feedback lands better if '
            'you listened first, and promoting the star works only if the '
            'behaviour has been addressed and safety is reasonable.',
        'Coaching time (one-to-ones) lifts junior engagement but above four '
            'hours a week slows delivery.',
        'If engagement falls below 30, someone resigns.',
        'This is a simplified teaching model of themes from organisational '
            'behaviour research, not a prediction of how real people react.',
      ];

  @override
  List<String> get orderOfEvents => const [
        'You choose your response and your coaching time',
        'The team reacts; indicators update',
        'Team members and stakeholders tell you how it landed',
        'Resignations are checked',
      ];

  @override
  List<String> get debriefQuestions => const [
        'What did you learn in week 1 that shaped later choices?',
        'How did you separate the star\'s results from their behaviour?',
        'Whose perspective did you weigh least, and what did that cost?',
        'Which intervention would you defend to HR, and which to the team?',
      ];

  @override
  String get memoPrompt =>
      'Write a note to your manager (about 300 words) on the team: the '
      'problem as you now understand it, the interventions you made, the '
      'evidence they worked or did not, and your plan for the next quarter.';

  @override
  TransferQuestion get transfer => const TransferQuestion(
        situation: 'A hospital ward\'s most experienced nurse is clinically '
            'excellent but regularly snaps at new nurses, who have stopped '
            'asking questions. Two near-misses were reported last month.',
        question: 'What is the most important first step for the ward '
            'manager?',
        options: [
          'Leave it: patient outcomes depend on the senior nurse.',
          'Give the senior nurse private, specific feedback on the '
              'behaviour and its effect on safety, and make speaking up an '
              'explicit expectation.',
          'Transfer the new nurses to another ward.',
          'Raise it at the next all-staff meeting so everyone hears it.',
        ],
        correctIndex: 1,
        explanation: 'When people stop asking questions, errors rise. '
            'Private, behaviour-specific feedback addresses the cause while '
            'protecting dignity; setting speak-up norms rebuilds safety.',
        prompt: 'Write the first two sentences you would say in that '
            'conversation.',
      );

  @override
  SimState initialState(String conditions, int seed) => {
        'performance': 70.0,
        'safety': conditions == 'alternative' ? 35.0 : 40.0,
        'star': 60.0,
        'juniors': 45.0,
        'choices': <String, dynamic>{},
        'attrition': 0.0,
        'starLeft': false,
        'juniorLeft': false,
      };

  double _health(SimState s) =>
      keys.fold<double>(0, (a, k) => a + d0(s[k])) / keys.length;

  @override
  Map<String, double> openingMetrics(SimState s) => {
        for (final k in keys) k: d0(s[k]),
        'teamHealth': _health(s),
        'attrition': 0,
      };

  @override
  List<DecisionSpec> decisionSpecs(SimState s, int round, String conditions) {
    final r = round.clamp(1, 4);
    return [
      DecisionSpec(
        id: 'action',
        group: 'Your response',
        label: const {
          1: 'How do you start?',
          2: 'How do you respond to the incident?',
          3: 'How do you handle the deadline?',
          4: 'How do you answer the star\'s request?',
        }[r]!,
        help: 'There is no option without a cost. Explain your reasoning in '
            'the journal.',
        kind: DecisionKind.choice,
        options: roundOptions[r]!,
        defaultValue: roundOptions[r]!.first.value,
        concept: const {
          1: 'psych-safety',
          2: 'feedback-sbi',
          3: 'psych-safety',
          4: 'motivation-retention',
        }[r]!,
      ),
      const DecisionSpec(
        id: 'coaching',
        group: 'Your time',
        label: 'One-to-one coaching this week',
        help: 'Hours spent coaching team members. Above four hours, your '
            'own delivery work slips.',
        kind: DecisionKind.slider,
        min: 0,
        max: 8,
        step: 1,
        unit: ' h',
        defaultValue: 2.0,
        concept: 'motivation-retention',
      ),
    ];
  }

  @override
  List<ValidationIssue> validate(
      SimState s, Decisions d, int round, String conditions) {
    final out = <ValidationIssue>[];
    final opts = roundOptions[round.clamp(1, 4)]!.map((o) => o.value);
    if (!opts.contains(d['action'])) {
      out.add(const ValidationIssue(Severity.error, 'Choose a response.',
          field: 'action'));
    }
    final h = numOf(d, 'coaching');
    if (h < 0 || h > 8) {
      out.add(const ValidationIssue(
          Severity.error, 'Coaching time must be 0–8 hours.',
          field: 'coaching'));
    }
    return out;
  }

  @override
  RoundBrief roundBrief(SimState s, int round, String conditions) {
    final evidence = <EvidenceDoc>[
      EvidenceDoc(
        id: 'pulse',
        title: 'Team pulse survey',
        type: 'Report',
        body: 'Anonymous weekly pulse (5 respondents).',
        table: [
          ['Statement', 'Agree'],
          ['I can raise a concern without fear',
            '${(d0(s['safety']) / 20).round()} of 5'],
          ['I get useful feedback on my work',
            '${(d0(s['juniors']) / 25).round().clamp(0, 5)} of 5'],
          ['Our team delivers what it promises',
            '${(d0(s['performance']) / 20).round()} of 5'],
        ],
      ),
    ];
    final messages = <StakeholderMessage>[];
    var title = 'Your first week';
    var situation = 'You have just become manager of a five-person '
        'analytics team. Arjun, the senior analyst, produces the team\'s '
        'best work and clients ask for him by name. Two junior analysts, '
        'Divya and Sameer, have gone quiet in meetings; your predecessor '
        'noted "friction" but did nothing.';
    var tests = 'Diagnosis before intervention.';
    switch (round) {
      case 1:
        evidence.add(const EvidenceDoc(
          id: 'review',
          title: 'Last performance review notes',
          type: 'Report',
          body: 'Arjun: "Exceptional technical output. Can be impatient with '
              'others." Divya: "Strong potential; lacks confidence in '
              'client settings." Sameer: "Reliable; rarely volunteers '
              'ideas."',
        ));
        messages.add(const StakeholderMessage('Arjun Kulkarni',
            'Senior analyst',
            'Welcome. Honestly, the fastest way to hit our targets is to let '
            'me run the client work.',
            subject: 'Welcome'));
        messages.add(const StakeholderMessage('HR business partner', 'HR',
            'Two exit interviews from this team last year mentioned "a '
            'difficult environment". Let me know if you need support.',
            subject: 'Team history'));
      case 2:
        title = 'An incident in a client meeting';
        situation = 'In a client review, Arjun interrupted Divya\'s '
            'presentation, said her model was "basically wrong" and '
            'presented his own. The client seemed satisfied; Divya left the '
            'meeting visibly upset.';
        tests = 'Giving feedback on behaviour without dismissing results.';
        messages.add(const StakeholderMessage('Divya Nair', 'Junior analyst',
            'I don\'t know if I should keep presenting to clients.',
            subject: '(no subject)', urgent: true));
        messages.add(const StakeholderMessage('Arjun Kulkarni',
            'Senior analyst',
            'The model had an error. I fixed it before the client noticed. '
            'You\'re welcome.',
            subject: 'Client review'));
      case 3:
        title = 'A deadline crunch';
        situation = 'A major client has brought a deliverable forward by a '
            'week. Arjun offers to "just do it all over the weekend". The '
            'juniors are capable of parts of the work but slower.';
        tests = 'Balancing short-term delivery with team capability.';
        messages.add(const StakeholderMessage('Client lead', 'Client',
            'We need the analysis by Friday. Can your team commit?',
            subject: 'Revised timeline', urgent: true));
      default:
        title = 'The star asks for more';
        situation = 'Arjun asks to be promoted to team lead and mentions a '
            'competitor\'s offer. The juniors have both asked you about '
            'their own growth.';
        tests = 'Recognising high performers without rewarding harmful '
            'behaviour.';
        messages.add(const StakeholderMessage('Arjun Kulkarni',
            'Senior analyst',
            'I have an offer elsewhere. I\'d rather stay — but I want to '
            'lead the team.',
            subject: 'My future here', urgent: true));
        messages.add(const StakeholderMessage('Sameer Gupta',
            'Junior analyst',
            'Could we talk about what my next step looks like?',
            subject: 'Career conversation'));
    }
    return RoundBrief(
        title: title,
        situation: situation,
        tests: tests,
        evidence: evidence,
        messages: messages);
  }

  @override
  RoundResult simulate(
      SimState before, Decisions d, int round, String conditions, int seed) {
    final s = cloneState(before);
    final rng = SeededRandom(seed * 37 + round * 1213);
    final choices = (s['choices'] as Map).cast<String, dynamic>();
    final action = strOf(d, 'action', roundOptions[round]!.first.value);
    choices['$round'] = action;
    final delta = [...effects[round]![action]!];

    // History-dependent effects.
    if (round == 2 && action == 'private' && choices['1'] == 'listen') {
      delta[2] += 8; // feedback from someone who listened lands better
    }
    if (round == 3 && action == 'pair' && d0(s['star']) < 45) {
      delta[2] -= 8; // a disengaged star resents mentoring duty
    }
    if (round == 4 && action == 'promote') {
      final addressed = choices['2'] == 'private' || choices['2'] == 'public';
      if (!addressed || d0(s['safety']) < 55) {
        delta[1] -= 8;
        delta[3] -= 8;
      }
    }
    if (conditions == 'alternative' && action == 'ignore') delta[1] -= 4;

    final hours = numOf(d, 'coaching');
    delta[3] += hours * 1.5;
    delta[1] += hours * 0.5;
    delta[0] -= math.max(0, hours - 4) * 1.5;

    final out = <String, double>{};
    for (var i = 0; i < keys.length; i++) {
      final k = keys[i];
      out[k] = (d0(s[k]) + delta[i] + rng.range(-2, 2)).clamp(0, 100)
          .toDouble();
    }
    var attrition = d0(s['attrition']);
    final outcome = <FeedbackItem>[];
    if (out['star']! < 30 && s['starLeft'] != true) {
      s['starLeft'] = true;
      attrition += 1;
      out['performance'] = (out['performance']! - 15).clamp(0, 100).toDouble();
      outcome.add(const FeedbackItem('Arjun resigned. Delivery will take '
          'months to recover.'));
    }
    if (out['juniors']! < 30 && s['juniorLeft'] != true) {
      s['juniorLeft'] = true;
      attrition += 1;
      out['performance'] = (out['performance']! - 6).clamp(0, 100).toDouble();
      outcome.add(const FeedbackItem('Divya resigned, citing the team '
          'environment.'));
    }
    for (final k in keys) {
      s[k] = out[k];
    }
    s['choices'] = choices;
    s['attrition'] = attrition;

    String move(String k, String label) {
      final dlt = out[k]! - d0(before[k]);
      final dir = dlt > 1
          ? 'rose'
          : dlt < -1
              ? 'fell'
              : 'held steady';
      return '$label $dir (${d0(before[k]).round()} → ${out[k]!.round()})';
    }

    final label =
        roundOptions[round]!.firstWhere((o) => o.value == action).label;
    outcome.insert(
        0,
        FeedbackItem('You chose "$label" and spent ${hours.round()} hours '
            'coaching. ${move('safety', 'Psychological safety')}; '
            '${move('star', 'Arjun\'s engagement')}; '
            '${move('juniors', 'the juniors\' engagement')}; '
            '${move('performance', 'delivery')}.'));

    final concept = <FeedbackItem>[];
    switch ('$round:$action') {
      case '1:listen':
        concept.add(const FeedbackItem(
            'Listening first gave you evidence about the problem and '
            'signalled that people\'s views matter — a foundation for '
            'psychological safety.',
            conceptId: 'psych-safety'));
      case '1:act':
      case '1:escalate':
        concept.add(const FeedbackItem(
            'Acting before diagnosing risks treating a symptom and makes '
            'the person you single out defensive.',
            conceptId: 'psych-safety'));
      case '2:private':
        concept.add(const FeedbackItem(
            'Private feedback that names the situation, the behaviour and '
            'its impact (SBI) separates what Arjun did from who he is.',
            conceptId: 'feedback-sbi'));
      case '2:public':
        concept.add(const FeedbackItem(
            'Correcting someone in public models the very behaviour you '
            'want to stop, and makes everyone more careful about speaking.',
            conceptId: 'feedback-sbi'));
      case '2:ignore':
        concept.add(const FeedbackItem(
            'Ignoring the behaviour told the whole team it is acceptable. '
            'Safety fell for everyone, not only Divya.',
            conceptId: 'psych-safety'));
      case '3:pair':
        concept.add(const FeedbackItem(
            'Pairing built junior capability and gave Arjun recognition as '
            'an expert — using his strength to repair the team.',
            conceptId: 'motivation-retention'));
      case '3:accept':
        concept.add(const FeedbackItem(
            'Letting the star carry the deadline worked this week but '
            'deepened the dependence that caused the problem.',
            conceptId: 'motivation-retention'));
      case '4:growth':
        concept.add(const FeedbackItem(
            'An expert career path recognises mastery without handing '
            'people management to someone who has not yet shown it.',
            conceptId: 'motivation-retention'));
      case '4:promote':
        concept.add(const FeedbackItem(
            'Promoting a high performer into management rewards results; '
            'whether it works depends on whether the behaviour has changed.',
            conceptId: 'motivation-retention'));
      case '4:counter':
        concept.add(const FeedbackItem(
            'Money alone rarely retains people who want growth and '
            'recognition; it can also look unfair to others.',
            conceptId: 'motivation-retention'));
    }
    if (hours >= 6) {
      concept.add(const FeedbackItem(
          'Heavy coaching helped engagement, but your own delivery work '
          'slipped. Managers trade time, too.',
          conceptId: 'motivation-retention'));
    }
    if (concept.isEmpty) {
      concept.add(const FeedbackItem(
          'Every option had costs; what matters is whether your reasoning '
          'weighed each person\'s perspective.',
          conceptId: 'psych-safety'));
    }

    final messages = <StakeholderMessage>[];
    if (out['safety']! - d0(before['safety']) > 6) {
      messages.add(const StakeholderMessage('Sameer Gupta', 'Junior analyst',
          'Thanks for this week. It feels easier to speak up.',
          subject: 'Thanks'));
    }
    if (out['star']! - d0(before['star']) < -8 && s['starLeft'] != true) {
      messages.add(const StakeholderMessage('Arjun Kulkarni',
          'Senior analyst',
          'I feel like I\'m being punished for caring about quality.',
          subject: 'Frustrated'));
    }

    return RoundResult(
      state: s,
      metrics: {
        for (final k in keys) k: out[k]!,
        'teamHealth': _health(s),
        'attrition': attrition,
      },
      ledger: const [],
      outcome: outcome,
      concept: concept,
      messages: messages,
    );
  }

  @override
  List<FeedbackItem> reasoningHints({
    required SimState before,
    required Decisions decisions,
    required RoundResult result,
    required double? predicted,
    required String assumptions,
  }) {
    final out = <FeedbackItem>[];
    final actual = result.metrics['teamHealth']!;
    if (predicted != null && (predicted - actual).abs() > 8) {
      out.add(FeedbackItem(predicted > actual
          ? 'Team health came in below your expectation. Whose reaction '
              'did you underestimate?'
          : 'Team health beat your expectation. Which effect did you not '
              'anticipate?'));
    }
    final a = assumptions.toLowerCase();
    if (!a.contains('divya') &&
        !a.contains('junior') &&
        !a.contains('team') &&
        !a.contains('sameer')) {
      out.add(const FeedbackItem(
          'Your assumptions focus on one person. How will the rest of the '
          'team read your choice?',
          conceptId: 'psych-safety'));
    }
    return out;
  }
}
