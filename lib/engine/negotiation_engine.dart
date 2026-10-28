import 'dart:math' as math;

import '../core/format.dart';
import '../core/seeded_random.dart';
import 'engine.dart';

/// "The Supplier Agreement" — a four-issue negotiation against a scripted
/// counterpart.
///
/// The student is the procurement lead at Tiffin Trail, a fictional
/// cloud-kitchen chain, negotiating a packaging contract with EcoPack.
/// Issues carry different weights for each side, so trading across issues
/// (logrolling) creates value that haggling over price alone cannot. The
/// counterpart only proposes those trades once it trusts the buyer enough
/// to share information.
class NegotiationEngine extends ScenarioEngine {
  static const id = 'supplier-agreement';

  static const issues = ['price', 'payment', 'volume', 'lead'];
  static const issueNames = {
    'price': 'Unit price',
    'payment': 'Payment terms',
    'volume': 'Annual volume commitment',
    'lead': 'Delivery lead time',
  };
  static const options = {
    'price': ['42', '44', '46', '48', '50'],
    'payment': ['30', '45', '60', '90'],
    'volume': ['5', '10', '15'],
    'lead': ['7', '14', '21'],
  };
  static String optionLabel(String issue, String v) => switch (issue) {
        'price' => '₹$v',
        'payment' => '$v days',
        'volume' => '$v lakh units',
        _ => '$v days',
      };

  /// Points to the buyer (you) and the supplier for each option.
  static const buyerPts = {
    'price': {'42': 40, '44': 30, '46': 20, '48': 10, '50': 0},
    'payment': {'30': 0, '45': 5, '60': 10, '90': 15},
    'volume': {'5': 15, '10': 8, '15': 0},
    'lead': {'7': 30, '14': 15, '21': 0},
  };
  static const supplierPts = {
    'price': {'42': 0, '44': 10, '46': 20, '48': 30, '50': 40},
    'payment': {'30': 30, '45': 20, '60': 10, '90': 0},
    'volume': {'5': 0, '10': 10, '15': 20},
    'lead': {'7': 0, '14': 5, '21': 10},
  };

  /// The buyer's best alternative: another supplier at ₹49, 60 days, no
  /// commitment, 21-day lead time.
  static const double batnaPoints = 30;
  static const double supplierReservation = 45;
  static const double annualUnits = 1000000;

  static const tactics = [
    ChoiceOption('interests', 'Share interests',
        'Explain what matters to you'),
    ChoiceOption('questions', 'Ask questions',
        'Probe their priorities'),
    ChoiceOption('anchor', 'Firm anchor', 'Hold a tough position'),
    ChoiceOption('walkaway', 'Signal walk-away', 'Cite your alternative'),
  ];

  @override
  String get scenarioId => id;
  @override
  String get version => '1.0.0';
  @override
  int get roundCount => 4;
  @override
  String get roundUnit => 'Session';
  @override
  String get predictionMetric => 'buyerPoints';
  @override
  String get ledgerTitle => 'Deal economics (annual)';

  @override
  List<MetricDef> get metrics => const [
        MetricDef('buyerPoints', 'Your value', MetricFormat.score,
            headline: true,
            description: 'Points for your side; your alternative supplier '
                'is worth 30.'),
        MetricDef('jointPoints', 'Joint value', MetricFormat.number,
            headline: true,
            description: 'Your points + supplier points (out of 200).'),
        MetricDef('relationship', 'Relationship', MetricFormat.score,
            headline: true),
        MetricDef('supplierPoints', 'Supplier value', MetricFormat.score),
        MetricDef('agreed', 'Agreement reached (1 = yes)',
            MetricFormat.number),
      ];

  @override
  List<String> get assumptions => const [
        'Four issues: unit price, payment terms, annual volume commitment '
            'and delivery lead time. Each option is worth points to each '
            'side; you see only your own points.',
        'Your alternative (BATNA): another supplier at ₹49, 60-day terms, '
            'no commitment and 21-day delivery, worth 30 points to you.',
        'The supplier accepts any package at or above its current '
            'aspiration, which falls each session. It never accepts below '
            'its walk-away point.',
        'Sharing interests and asking questions build trust; trust makes '
            'the supplier propose trades across issues. Hard tactics can '
            'win concessions or damage the relationship.',
        'If there is no agreement after session 4, you use your '
            'alternative. After an agreement, later sessions test how you '
            'manage the contract.',
        'The supplier\'s exact points and walk-away are hidden, as they '
            'would be in a real negotiation.',
      ];

  @override
  List<String> get orderOfEvents => const [
        'You table a package and choose your approach',
        'The supplier evaluates it against its aspiration',
        'It accepts, or replies with a counter-offer',
        'Trust and the relationship are updated',
      ];

  @override
  List<String> get debriefQuestions => const [
        'Which issues mattered most to you, and which did you discover '
            'mattered most to the supplier?',
        'Where did you create value by trading across issues rather than '
            'splitting the difference on price?',
        'How did your alternative (BATNA) shape your offers?',
        'How did your approach affect the relationship you will need '
            'during the contract?',
      ];

  @override
  String get memoPrompt =>
      'Write a negotiation debrief (about 300 words) for your manager: the '
      'deal you reached (or why you walked away), the value created, what '
      'you learned about the supplier\'s interests and what you would do '
      'differently.';

  @override
  TransferQuestion get transfer => const TransferQuestion(
        situation: 'You are negotiating a job offer. The company says the '
            'salary band is fixed, but you care a lot about remote work and '
            'a later start date; the hiring manager has mentioned a hard '
            'project deadline in the first month.',
        question: 'Which approach is most likely to create value?',
        options: [
          'Push hard on salary anyway — everything is negotiable.',
          'Accept the offer as is to avoid seeming difficult.',
          'Offer to start early on the deadline project in exchange for '
              'remote-work flexibility.',
          'Mention a competing offer you do not have.',
        ],
        correctIndex: 2,
        explanation: 'Trade something cheap for you and valuable to them '
            '(an early start for the deadline) for something valuable to '
            'you and cheap for them (remote work). That is logrolling.',
        prompt: 'What questions would you ask to find more such trades?',
      );

  double _points(Map<String, String> pkg, Map<String, Map<String, int>> t) =>
      issues.fold<double>(0, (a, i) => a + t[i]![pkg[i]]!);

  double buyerValue(Map<String, String> pkg) => _points(pkg, buyerPts);
  double supplierValue(Map<String, String> pkg) => _points(pkg, supplierPts);

  double _aspiration(int round, String c) {
    final base = c == 'alternative'
        ? const [88.0, 76.0, 64.0, 52.0]
        : const [85.0, 70.0, 58.0, 48.0];
    return base[(round - 1).clamp(0, 3)];
  }

  Iterable<Map<String, String>> _allPackages() sync* {
    for (final p in options['price']!) {
      for (final pay in options['payment']!) {
        for (final v in options['volume']!) {
          for (final l in options['lead']!) {
            yield {'price': p, 'payment': pay, 'volume': v, 'lead': l};
          }
        }
      }
    }
  }

  /// The supplier's counter-offer. With trust it proposes the package best
  /// for the buyer among those meeting its aspiration (an efficient trade);
  /// without trust it concedes on price only.
  Map<String, String> counterOffer(double aspiration, bool trusting) {
    if (trusting) {
      Map<String, String>? best;
      for (final p in _allPackages()) {
        if (supplierValue(p) < aspiration) continue;
        if (best == null ||
            buyerValue(p) > buyerValue(best) ||
            (buyerValue(p) == buyerValue(best) &&
                supplierValue(p) > supplierValue(best))) {
          best = p;
        }
      }
      return best!;
    }
    for (final price in options['price']!) {
      final p = {'price': price, 'payment': '30', 'volume': '15', 'lead': '21'};
      if (supplierValue(p) >= aspiration) return p;
    }
    return const {'price': '50', 'payment': '30', 'volume': '15', 'lead': '21'};
  }

  @override
  SimState initialState(String conditions, int seed) => {
        'agreed': false,
        'deal': null,
        'relationship': 50.0,
        'trust': 0.0,
        'revealed': false,
        'hardened': 0.0,
        'counter': {'price': '50', 'payment': '30', 'volume': '15',
          'lead': '21'},
        'buyerPoints': batnaPoints,
        'supplierPoints': 0.0,
        'offers': <dynamic>[],
      };

  @override
  Map<String, double> openingMetrics(SimState s) => {
        'buyerPoints': batnaPoints,
        'jointPoints': batnaPoints,
        'relationship': 50,
        'supplierPoints': 0,
        'agreed': 0,
      };

  @override
  List<DecisionSpec> decisionSpecs(SimState s, int round, String conditions) {
    if (s['agreed'] == true) {
      return const [
        DecisionSpec(
          id: 'manage',
          group: 'Contract management',
          label: 'How do you respond?',
          help: 'The contract is signed. How you manage it decides whether '
              'its value is realised.',
          kind: DecisionKind.choice,
          options: [
            ChoiceOption('collaborate', 'Collaborate',
                'Joint problem-solving'),
            ChoiceOption('enforce', 'Enforce terms', 'Apply penalties'),
            ChoiceOption('squeeze', 'Reopen price', 'Push for more'),
          ],
          defaultValue: 'collaborate',
          concept: 'negotiation-relationship',
        ),
      ];
    }
    final counter = (s['counter'] as Map).cast<String, String>();
    return [
      for (final i in issues)
        DecisionSpec(
          id: i,
          group: 'Your package',
          label: issueNames[i]!,
          help: 'Your points: ${options[i]!.map((o) => '${optionLabel(i, o)} '
              '= ${buyerPts[i]![o]}').join(' · ')}',
          kind: DecisionKind.choice,
          options: [
            for (final o in options[i]!) ChoiceOption(o, optionLabel(i, o)),
          ],
          defaultValue: const {
            'price': '46',
            'payment': '45',
            'volume': '10',
            'lead': '14',
          }[i]!,
          concept: i == 'price' ? 'batna-reservation' : 'integrative-negotiation',
        ),
      const DecisionSpec(
        id: 'tactic',
        group: 'Your approach',
        label: 'Approach this session',
        help: 'How you open the conversation.',
        kind: DecisionKind.choice,
        options: tactics,
        defaultValue: 'questions',
        concept: 'integrative-negotiation',
      ),
      DecisionSpec(
        id: 'acceptCounter',
        group: 'Your approach',
        label: 'Accept the supplier\'s last proposal instead?',
        help: 'Worth ${formatInt(buyerValue(counter))} points to you '
            '(${_pkgText(counter)}).',
        kind: DecisionKind.toggle,
        defaultValue: false,
        concept: 'batna-reservation',
      ),
    ];
  }

  static String _pkgText(Map<String, String> p) =>
      issues.map((i) => optionLabel(i, p[i]!)).join(', ');

  @override
  List<ValidationIssue> validate(
      SimState s, Decisions d, int round, String conditions) {
    final out = <ValidationIssue>[];
    if (s['agreed'] == true) return out;
    for (final i in issues) {
      if (!options[i]!.contains(d[i])) {
        out.add(ValidationIssue(
            Severity.error, 'Choose an option for ${issueNames[i]}.',
            field: i));
      }
    }
    if (out.isNotEmpty) return out;
    final pkg = {for (final i in issues) i: d[i] as String};
    final counter = (s['counter'] as Map).cast<String, String>();
    final value = boolOf(d, 'acceptCounter')
        ? buyerValue(counter)
        : buyerValue(pkg);
    if (value < batnaPoints) {
      out.add(ValidationIssue(
          Severity.warning,
          'This package is worth ${formatInt(value)} points to you — less '
          'than your alternative supplier (30).'));
    }
    return out;
  }

  @override
  RoundBrief roundBrief(SimState s, int round, String conditions) {
    final counter = (s['counter'] as Map).cast<String, String>();
    final evidence = <EvidenceDoc>[
      EvidenceDoc(
        id: 'scoring',
        title: 'Your scoring sheet',
        type: 'Report',
        body: 'Points your company assigns to each option. Your '
            'alternative supplier is worth 30 points.',
        table: [
          ['Issue', 'Options (your points)'],
          for (final i in issues)
            [
              issueNames[i]!,
              options[i]!
                  .map((o) => '${optionLabel(i, o)} (${buyerPts[i]![o]})')
                  .join(', '),
            ],
        ],
      ),
      const EvidenceDoc(
        id: 'batna',
        title: 'Alternative supplier quote',
        type: 'Email',
        body: 'GreenWrap can supply at ₹49 a unit, 60-day terms, no volume '
            'commitment and 21-day delivery. Quality is acceptable but '
            'their lead time would force us to hold more stock.',
      ),
      const EvidenceDoc(
        id: 'intel',
        title: 'Market intelligence on EcoPack',
        type: 'Market information',
        body: 'EcoPack has just expanded its plant and is believed to have '
            'spare capacity. Industry contacts say several packaging firms '
            'are under pressure from rising working-capital costs.',
      ),
    ];
    if (s['revealed'] == true) {
      evidence.add(const EvidenceDoc(
        id: 'priorities',
        title: 'What EcoPack told you',
        type: 'Email',
        body: 'From the conversation: "Cash flow is our biggest worry since '
            'the expansion — fast payment matters to us more than a rupee '
            'on price. A firm volume commitment would help us fill the new '
            'line. Delivery speed is not hard for us now that we have '
            'capacity."',
      ));
    }
    final messages = <StakeholderMessage>[];
    var title = 'Opening session';
    var situation = 'You lead procurement at Tiffin Trail, a cloud-kitchen '
        'chain using about 10 lakh food containers a year. EcoPack has '
        'opened at ${_pkgText(counter)}. Your operations team needs fast '
        'delivery; finance wants a lower price.';
    var tests = 'Preparation: knowing your alternative and your priorities.';
    if (s['agreed'] == true) {
      final deal = (s['deal'] as Map).cast<String, String>();
      title = switch (round) {
        2 => 'Onboarding the supplier',
        3 => 'A late delivery',
        _ => 'Cost increase request',
      };
      situation = switch (round) {
        2 => 'The contract (${_pkgText(deal)}) is signed. EcoPack asks for '
            'weekly demand forecasts so it can plan production; your '
            'planners are busy and see it as extra work.',
        3 => 'EcoPack delivered a week late during a peak weekend. Your '
            'kitchens ran short and the operations head is angry.',
        _ => 'EcoPack asks for a meeting: its resin costs have risen and it '
            'wants to discuss the terms (${_pkgText(deal)}).',
      };
      tests = 'Managing the relationship after the deal.';
      messages.add(StakeholderMessage(
          round == 3 ? 'Pooja Shah' : 'Ravi Menon',
          round == 3 ? 'Head of operations' : 'EcoPack account director',
          switch (round) {
            2 => 'Sharing forecasts would help us hit the lead time every '
                'week. Can your team send them?',
            3 => 'This is exactly what the lead-time clause was for. What '
                'are we doing about it?',
            _ => 'We value this partnership. Can we find a way through our '
                'cost increase together?',
          },
          subject: switch (round) {
            2 => 'Forecast sharing',
            3 => 'Late delivery',
            _ => 'Contract discussion',
          },
          urgent: round == 3));
    } else if (round > 1) {
      title = round == roundCount ? 'Final session' : 'Session $round';
      situation = 'EcoPack\'s latest proposal: ${_pkgText(counter)}. '
          '${round == roundCount ? 'This is the last session: if you do not '
              'agree, you will go with your alternative supplier.' : 'Make '
              'your next move.'}';
      tests = round == roundCount
          ? 'Closing: comparing the final offer with your alternative.'
          : 'Exploring trades across issues.';
      messages.add(StakeholderMessage('Ravi Menon', 'EcoPack account director',
          s['trust'] as double >= 1
              ? 'I think there is a deal here that works for both of us. '
                  'Our proposal reflects what you told us matters.'
              : 'This is about as far as we can go on price.',
          subject: 'Our proposal'));
    } else {
      messages.add(const StakeholderMessage('Meghna Iyer', 'CFO',
          'Get the price down — every rupee is ₹10 L a year.',
          subject: 'Packaging contract'));
      messages.add(const StakeholderMessage('Pooja Shah', 'Head of operations',
          'Honestly, delivery speed matters more to us than a rupee or two. '
          'With 21-day delivery we have to hold weeks of stock.',
          subject: 'Re: Packaging contract'));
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
    final rng = SeededRandom(seed * 29 + round * 1777);
    var relationship = d0(s['relationship']);
    final outcome = <FeedbackItem>[];
    final concept = <FeedbackItem>[];
    final messages = <StakeholderMessage>[];

    if (s['agreed'] == true) {
      final deal = (s['deal'] as Map).cast<String, String>();
      var bp = buyerValue(deal), sp = supplierValue(deal);
      final action = strOf(d, 'manage', 'collaborate');
      switch (action) {
        case 'collaborate':
          relationship += 12;
          if (round == 4) {
            // Agree to a modest change in exchange for faster delivery.
            sp += 4;
            bp -= 2;
          }
          outcome.add(const FeedbackItem('You worked through the issue '
              'with EcoPack and agreed a joint improvement plan.'));
          concept.add(const FeedbackItem(
              'Contract value depends on performance. Collaborative '
              'problem-solving keeps a supplier invested in your success.',
              conceptId: 'negotiation-relationship'));
        case 'enforce':
          relationship -= 8;
          bp += round == 4 ? 0 : 2;
          outcome.add(const FeedbackItem('You applied the contract '
              'penalty. EcoPack paid, but the tone of the relationship '
              'cooled.'));
          concept.add(const FeedbackItem(
              'Enforcing terms is legitimate and signals that commitments '
              'matter; used alone it can make the supplier do only the '
              'minimum.',
              conceptId: 'negotiation-relationship'));
        case 'squeeze':
          relationship -= 25;
          if (relationship < 30 || rng.nextDouble() < 0.4) {
            outcome.add(const FeedbackItem('EcoPack refused to reopen the '
                'price and has started deprioritising your orders.'));
            bp -= 10;
          } else {
            bp += 5;
            sp -= 5;
            outcome.add(const FeedbackItem('EcoPack reluctantly gave a '
                'small price concession.'));
          }
          concept.add(const FeedbackItem(
              'Reopening a signed deal for more value spends trust you may '
              'need later — the shadow of the future.',
              conceptId: 'negotiation-relationship'));
      }
      relationship = relationship.clamp(0, 100).toDouble();
      s['relationship'] = relationship;
      s['buyerPoints'] = bp;
      s['supplierPoints'] = sp;
      return RoundResult(
        state: s,
        metrics: {
          'buyerPoints': bp,
          'jointPoints': bp + sp,
          'relationship': relationship,
          'supplierPoints': sp,
          'agreed': 1,
        },
        ledger: _ledger(deal),
        outcome: outcome,
        concept: concept,
        messages: messages,
      );
    }

    final counter = (s['counter'] as Map).cast<String, String>();
    final pkg = {for (final i in issues) i: (d[i] as String?) ?? counter[i]!};
    final tactic = strOf(d, 'tactic', 'questions');
    var trust = d0(s['trust']);
    var hardened = d0(s['hardened']);
    var aspiration = _aspiration(round, conditions) + hardened;

    switch (tactic) {
      case 'interests':
        trust += 1;
        relationship += 10;
        aspiration -= 3;
        s['revealed'] = true;
      case 'questions':
        trust += 1;
        relationship += 6;
        s['revealed'] = true;
      case 'anchor':
        if (supplierValue(pkg) < 30) {
          relationship -= 10;
          hardened += 3;
        } else {
          aspiration -= 3;
        }
      case 'walkaway':
        if (supplierValue(pkg) >= 40) {
          aspiration -= 8;
          relationship -= 3;
        } else {
          relationship -= 18;
          hardened += 5;
          trust = math.max(0, trust - 1);
        }
    }
    aspiration = math.max(aspiration, supplierReservation);
    relationship = relationship.clamp(0, 100).toDouble();

    Map<String, String>? deal;
    if (boolOf(d, 'acceptCounter')) {
      deal = counter;
      outcome.add(FeedbackItem('You accepted EcoPack\'s proposal: '
          '${_pkgText(counter)}.'));
    } else if (supplierValue(pkg) >= aspiration) {
      deal = pkg;
      outcome.add(FeedbackItem('EcoPack accepted your package: '
          '${_pkgText(pkg)}.'));
    }

    double bp, sp;
    if (deal != null) {
      s['agreed'] = true;
      s['deal'] = deal;
      bp = buyerValue(deal);
      sp = supplierValue(deal);
      if (bp + sp >= 140) {
        concept.add(FeedbackItem(
            'Joint value ${formatInt(bp + sp)} of 200. You traded on issues '
            'the two sides value differently — that is how value is '
            'created, not just claimed.',
            conceptId: 'integrative-negotiation'));
      } else {
        concept.add(FeedbackItem(
            'Joint value is ${formatInt(bp + sp)} of 200. A different mix '
            'of terms could have made both sides better off — compare '
            'what each side said mattered.',
            conceptId: 'integrative-negotiation'));
      }
      if (bp < batnaPoints) {
        concept.add(const FeedbackItem(
            'This deal is worth less to you than your alternative supplier. '
            'Your BATNA is the floor below which you should walk away.',
            conceptId: 'batna-reservation'));
      }
    } else {
      final trusting = trust >= 1 && relationship >= 50;
      final next = counterOffer(
          round < roundCount ? _aspiration(round + 1, conditions) + hardened
              : aspiration,
          trusting);
      s['counter'] = next;
      outcome.add(FeedbackItem('EcoPack declined your package '
          '(${_pkgText(pkg)}) and proposed ${_pkgText(next)} — worth '
          '${formatInt(buyerValue(next))} points to you.'));
      if (round == roundCount) {
        outcome.add(const FeedbackItem('No agreement was reached. You will '
            'use GreenWrap, your alternative supplier.'));
      }
      bp = batnaPoints;
      sp = 0;
      if (!trusting && trust < 1) {
        concept.add(const FeedbackItem(
            'EcoPack only conceded on price. Without information about '
            'your priorities — or theirs — a counterpart cannot propose '
            'trades across issues.',
            conceptId: 'integrative-negotiation'));
      } else if (trusting) {
        concept.add(const FeedbackItem(
            'Because you exchanged information, EcoPack proposed a trade '
            'across issues rather than a price-only concession.',
            conceptId: 'integrative-negotiation'));
      }
    }
    if (tactic == 'walkaway' && supplierValue(pkg) < 40) {
      concept.add(const FeedbackItem(
          'A walk-away threat attached to an extreme offer read as a bluff '
          'and hardened the supplier.',
          conceptId: 'batna-reservation'));
    }

    s['trust'] = trust;
    s['hardened'] = hardened;
    s['relationship'] = relationship;
    s['buyerPoints'] = bp;
    s['supplierPoints'] = sp;
    (s['offers'] as List).add(pkg);

    if (relationship < 35) {
      messages.add(const StakeholderMessage('Ravi Menon',
          'EcoPack account director',
          'I have to be honest — my management is questioning whether this '
          'account is worth the effort.',
          subject: 'Our relationship'));
    }

    return RoundResult(
      state: s,
      metrics: {
        'buyerPoints': bp,
        'jointPoints': bp + sp,
        'relationship': relationship,
        'supplierPoints': sp,
        'agreed': deal != null ? 1 : 0,
      },
      ledger: deal != null ? _ledger(deal) : _ledgerBatna(),
      outcome: outcome,
      concept: concept,
      messages: messages,
    );
  }

  List<LedgerLine> _ledger(Map<String, String> deal) {
    final price = double.parse(deal['price']!);
    final cost = price * annualUnits;
    final alt = 49 * annualUnits;
    return [
      LedgerLine('Annual cost at agreed price (₹${deal['price']} × 10 L)',
          -cost),
      LedgerLine('Annual cost with the alternative (₹49 × 10 L)', -alt),
      LedgerLine('Price saving against the alternative', alt - cost,
          isTotal: true),
    ];
  }

  List<LedgerLine> _ledgerBatna() => const [
        LedgerLine('No agreement yet: alternative at ₹49 × 10 L units',
            -49 * annualUnits,
            isTotal: true),
      ];

  @override
  List<FeedbackItem> reasoningHints({
    required SimState before,
    required Decisions decisions,
    required RoundResult result,
    required double? predicted,
    required String assumptions,
  }) {
    final out = <FeedbackItem>[];
    final actual = result.metrics['buyerPoints']!;
    if (predicted != null && predicted - actual > 15) {
      out.add(const FeedbackItem(
          'You expected more value than you secured. Were you assuming the '
          'supplier valued the issues the same way you do?',
          conceptId: 'integrative-negotiation'));
    }
    final a = assumptions.toLowerCase();
    if (!a.contains('batna') &&
        !a.contains('alternative') &&
        !a.contains('walk')) {
      out.add(const FeedbackItem(
          'Your assumptions do not mention your alternative. Every offer '
          'should be compared with what you get if you walk away.',
          conceptId: 'batna-reservation'));
    }
    return out;
  }
}
