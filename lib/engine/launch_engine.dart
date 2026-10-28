import 'dart:math' as math;

import '../core/format.dart';
import '../core/seeded_random.dart';
import 'engine.dart';

/// "Launch on a Limited Budget" — segmentation, channel mix, CAC and LTV.
///
/// The student is growth marketer at Haldi & Co, a fictional direct-to-
/// consumer skincare start-up launching online with ₹10 L a month. They
/// choose a target segment and price, and split the budget across four
/// channels whose returns diminish and differ by segment.
class LaunchEngine extends ScenarioEngine {
  static const id = 'launch-limited-budget';

  static const double budget = 1000000;
  static const double variableCost = 240;
  static const double fixedCosts = 200000;
  static const double halfSat = 150000;
  static const double refPrice = 599;

  static const segments = ['genz', 'pros', 'value'];
  static const segmentNames = {
    'genz': 'Students & young urban (18–24)',
    'pros': 'Working professionals (25–40)',
    'value': 'Value-conscious families',
  };
  static const channels = ['search', 'social', 'influencer', 'marketplace'];
  static const channelNames = {
    'search': 'Search ads',
    'social': 'Social & short video',
    'influencer': 'Influencers',
    'marketplace': 'Marketplace ads',
  };

  /// New customers per ₹1 L at low spend, by channel and segment.
  static const effectiveness = {
    'search': {'genz': 135.0, 'pros': 210.0, 'value': 165.0},
    'social': {'genz': 330.0, 'pros': 180.0, 'value': 195.0},
    'influencer': {'genz': 390.0, 'pros': 135.0, 'value': 120.0},
    'marketplace': {'genz': 150.0, 'pros': 165.0, 'value': 330.0},
  };
  static const elasticity = {'genz': 1.6, 'pros': 0.9, 'value': 2.2};
  static const baseRetention = {'genz': 0.55, 'pros': 0.72, 'value': 0.50};

  @override
  String get scenarioId => id;
  @override
  String get version => '1.0.0';
  @override
  int get roundCount => 4;
  @override
  String get roundUnit => 'Month';
  @override
  String get predictionMetric => 'newCustomers';

  @override
  List<MetricDef> get metrics => const [
        MetricDef('newCustomers', 'New customers', MetricFormat.number,
            headline: true),
        MetricDef('cac', 'Customer acquisition cost', MetricFormat.rupees,
            headline: true,
            higherIsBetter: false,
            description: 'Marketing spend ÷ new customers.'),
        MetricDef('ltvCac', 'LTV ÷ CAC', MetricFormat.number,
            headline: true,
            description: 'Lifetime contribution of a customer ÷ cost to '
                'acquire. Above 3 is healthy for a D2C brand.'),
        MetricDef('activeCustomers', 'Active subscribers', MetricFormat.number,
            headline: true),
        MetricDef('profit', 'Monthly profit', MetricFormat.lakh,
            headline: true),
        MetricDef('revenue', 'Revenue', MetricFormat.lakh),
        MetricDef('retention', 'Monthly retention', MetricFormat.percent),
        MetricDef('spend', 'Marketing spend', MetricFormat.lakh,
            higherIsBetter: false),
        MetricDef('cumulativeProfit', 'Cumulative profit', MetricFormat.lakh),
      ];

  @override
  List<String> get assumptions => [
        'Budget ${formatLakh(budget)} a month across four channels. Fixed '
            'costs ${formatLakh(fixedCosts)} a month.',
        'Each channel reaches segments differently. Returns diminish: '
            'customers = effectiveness × ₹1.5 L × ln(1 + spend ÷ ₹1.5 L).',
        'Price affects conversion by segment (elasticity 1.6 for young '
            'urban, 0.9 for professionals, 2.2 for value families) relative '
            'to a ₹599 category price.',
        'Customers buy one pack a month and stay with a monthly retention '
            'that depends on segment fit and price.',
        'Variable cost ₹240 a pack including shipping.',
        'Channel results vary by ±10% (influencers ±30%), seeded. These are '
            'teaching assumptions, not benchmarks.',
      ];

  @override
  List<String> get orderOfEvents => const [
        'Your budget is spent across channels',
        'Each channel converts customers in each segment',
        'Existing subscribers renew at the retention rate',
        'Revenue, contribution and profit are calculated',
      ];

  @override
  List<String> get debriefQuestions => const [
        'Why did you choose your target segment, and did the channel data '
            'support it?',
        'Where did extra spend in a channel stop paying for itself?',
        'How did price affect both acquisition and retention?',
        'Was your LTV ÷ CAC improving, and what drove it?',
      ];

  @override
  String get memoPrompt =>
      'Write a go-to-market memo (about 300 words) for the next quarter: '
      'target segment, price, channel budget split and the CAC and LTV you '
      'expect, with the evidence from your launch.';

  @override
  TransferQuestion get transfer => const TransferQuestion(
        situation: 'A meal-kit company spends ₹30 L to acquire 10,000 '
            'customers. Each order earns ₹150 contribution, customers order '
            'once a month and 80% stay each month.',
        question: 'Roughly what is LTV ÷ CAC?',
        options: ['0.5', '1.0', '2.5', '5.0'],
        correctIndex: 2,
        explanation: 'CAC = ₹300. Expected lifetime ≈ 1 ÷ (1 − 0.8) = 5 '
            'months, so LTV ≈ 5 × ₹150 = ₹750. LTV ÷ CAC ≈ 2.5.',
        prompt: 'Name two levers that would raise the ratio and how you '
            'would test them.',
      );

  bool _socialPriceRise(String c, int round) =>
      round >= (c == 'alternative' ? 3 : 2);
  int _viralRound(String c) => c == 'alternative' ? 2 : 3;
  int get _saleRound => 4;

  double _effect(String c, String ch, String seg, int round) {
    var e = effectiveness[ch]![seg]!;
    if (ch == 'social' && _socialPriceRise(c, round)) e /= 1.3;
    return e;
  }

  double retentionFor(String seg, double price) {
    final r = baseRetention[seg]! - (price - refPrice) / 1000 * 0.15;
    return r.clamp(0.2, 0.9).toDouble();
  }

  @override
  SimState initialState(String conditions, int seed) => {
        'segment': 'pros',
        'active': 0.0,
        'cumProfit': 0.0,
        'lastPrice': 599.0,
        'lastSpend': {for (final c in channels) c: 250000.0},
        'lastNew': {for (final c in channels) c: 0.0},
        'influencerHit': false,
      };

  @override
  Map<String, double> openingMetrics(SimState s) => const {
        'newCustomers': 0,
        'cac': 0,
        'ltvCac': 0,
        'activeCustomers': 0,
        'profit': 0,
        'revenue': 0,
        'retention': 0,
        'spend': 0,
        'cumulativeProfit': 0,
      };

  @override
  List<DecisionSpec> decisionSpecs(SimState s, int round, String conditions) {
    final last = (s['lastSpend'] as Map);
    return [
      if (round == 1)
        DecisionSpec(
          id: 'segment',
          group: 'Targeting',
          label: 'Target segment',
          help: 'Creative and landing pages are built for this segment; '
              'other segments convert at a third of the rate.',
          kind: DecisionKind.choice,
          options: [
            for (final seg in segments)
              ChoiceOption(seg, segmentNames[seg]!.split(' (').first),
          ],
          defaultValue: 'pros',
          concept: 'segmentation-targeting',
        ),
      DecisionSpec(
        id: 'price',
        group: 'Offer',
        label: 'Price per monthly pack',
        help: 'Category reference price ₹599.',
        kind: DecisionKind.slider,
        min: 399,
        max: 999,
        step: 50,
        format: MetricFormat.rupees,
        defaultValue: d0(s['lastPrice']),
        concept: 'cac-ltv',
      ),
      if (round == _saleRound)
        const DecisionSpec(
          id: 'joinSale',
          group: 'Offer',
          label: 'Join the marketplace festival sale?',
          help: '20% off this month only; marketplace traffic doubles.',
          kind: DecisionKind.toggle,
          defaultValue: false,
          concept: 'cac-ltv',
        ),
      for (final c in channels)
        DecisionSpec(
          id: 'spend_$c',
          group: 'Channel budget',
          label: channelNames[c]!,
          help: 'Monthly spend. Total across channels ≤ ${formatLakh(budget)}.',
          kind: DecisionKind.slider,
          min: 0,
          max: 600000,
          step: 25000,
          format: MetricFormat.lakh,
          defaultValue: d0(last[c]),
          concept: 'channel-mix',
        ),
    ];
  }

  @override
  List<ValidationIssue> validate(
      SimState s, Decisions d, int round, String conditions) {
    final out = <ValidationIssue>[];
    final total =
        channels.fold<double>(0, (a, c) => a + numOf(d, 'spend_$c'));
    if (total > budget + 0.5) {
      out.add(ValidationIssue(
          Severity.error,
          'Channel spend totals ${formatLakh(total)}, over the '
          '${formatLakh(budget)} budget.'));
    }
    if (total < budget * 0.5) {
      out.add(ValidationIssue(
          Severity.warning,
          'You are spending ${formatLakh(total)} of a '
          '${formatLakh(budget)} budget. Unspent budget does not carry '
          'over.'));
    }
    final price = numOf(d, 'price');
    if (price < 399 || price > 999) {
      out.add(const ValidationIssue(
          Severity.error, 'Price must be between ₹399 and ₹999.',
          field: 'price'));
    }
    return out;
  }

  @override
  RoundBrief roundBrief(SimState s, int round, String conditions) {
    final lastNew = s['lastNew'] as Map;
    final lastSpend = s['lastSpend'] as Map;
    final evidence = <EvidenceDoc>[
      EvidenceDoc(
        id: 'research',
        title: 'Pre-launch research: channel reach by segment',
        type: 'Market information',
        body: 'Pilot campaigns: new customers per ₹1 L of spend at low '
            'spend levels, at a ₹599 price. Expect diminishing returns as '
            'spend rises.',
        table: [
          ['Channel', for (final sg in segments) segmentNames[sg]!.split(' (').first],
          for (final c in channels)
            [
              channelNames[c]!,
              for (final sg in segments)
                formatInt(effectiveness[c]![sg]!),
            ],
        ],
      ),
      EvidenceDoc(
        id: 'segments',
        title: 'Segment profiles',
        type: 'Customer data',
        body: 'Survey of 1,200 skincare buyers (simulated).',
        table: [
          ['Segment', 'Price sensitivity', 'Repeat intent'],
          for (final sg in segments)
            [
              segmentNames[sg]!,
              elasticity[sg]! > 1.5
                  ? 'High'
                  : elasticity[sg]! > 1
                      ? 'Medium'
                      : 'Low',
              formatPercent(baseRetention[sg]!, decimals: 0),
            ],
        ],
      ),
    ];
    if (round > 1) {
      evidence.add(EvidenceDoc(
        id: 'attribution',
        title: 'Last month: channel attribution',
        type: 'Report',
        body: 'New customers attributed to each channel.',
        table: [
          ['Channel', 'Spend', 'New customers', 'Cost per customer'],
          for (final c in channels)
            [
              channelNames[c]!,
              formatLakh(d0(lastSpend[c])),
              formatInt(d0(lastNew[c])),
              d0(lastNew[c]) > 0
                  ? formatRupees(d0(lastSpend[c]) / d0(lastNew[c]))
                  : '—',
            ],
        ],
      ));
    }
    final messages = <StakeholderMessage>[];
    final headlines = <String>[];
    var title = 'Launch month';
    var situation = 'Haldi & Co launches its turmeric-and-neem face care '
        'subscription online. You have ${formatLakh(budget)} a month for '
        'four months. Choose who to target, the price, and how to split the '
        'budget.';
    var tests = 'Segment choice backed by channel evidence.';
    if (round == 1) {
      messages.add(const StakeholderMessage('Ritika Bose', 'Founder',
          'Investors will look at CAC and how many subscribers stay. Don\'t '
          'chase vanity numbers.',
          subject: 'What the board will look at'));
      headlines.add('D2C beauty brands shift budgets from paid social to '
          'creators and quick-commerce (simulated).');
    }
    if (_socialPriceRise(conditions, round) &&
        !_socialPriceRise(conditions, round - 1)) {
      title = 'Social ad prices jump';
      situation = 'The main social platform has raised ad prices by about '
          '30% in your category. Each rupee on social now buys less reach.';
      tests = 'Reallocating budget at the margin.';
      headlines.add('Ad auction prices climb as more brands compete for '
          'short-video inventory (simulated).');
    }
    if (round == _viralRound(conditions)) {
      title = 'A creator wants to feature you';
      situation = 'A well-known skincare creator has offered a paid '
          'feature. Influencer results are volatile: a good video can '
          'double results, a poor one can halve them.';
      tests = 'Weighing a high-variance channel.';
      messages.add(const StakeholderMessage('Kabir Anand', 'Social lead',
          'This creator\'s audience is mostly 18–24. Could be huge — or '
          'nothing.',
          subject: 'Creator collaboration'));
    }
    if (round == _saleRound) {
      title = 'Marketplace festival sale';
      situation = 'The marketplace is running its festival sale. Joining '
          'means 20% off this month; traffic to your listing doubles.';
      tests = 'Whether discount-driven customers are worth acquiring.';
      messages.add(const StakeholderMessage('Marketplace account manager',
          'Partner',
          'Brands in the sale typically see 2× traffic. The discount is '
          'required to be featured.',
          subject: 'Festival sale participation'));
    }
    return RoundBrief(
        title: title,
        situation: situation,
        tests: tests,
        evidence: evidence,
        messages: messages,
        headlines: headlines);
  }

  @override
  RoundResult simulate(
      SimState before, Decisions d, int round, String conditions, int seed) {
    final s = cloneState(before);
    final rng = SeededRandom(seed * 23 + round * 3571);
    if (round == 1) s['segment'] = strOf(d, 'segment', 'pros');
    final seg = s['segment'] as String;
    final listPrice = numOf(d, 'price', 599);
    final sale = round == _saleRound && boolOf(d, 'joinSale');
    final price = sale ? listPrice * 0.8 : listPrice;

    final newBy = <String, double>{};
    var newTotal = 0.0, spend = 0.0;
    var saleNew = 0.0;
    for (final c in channels) {
      final x = numOf(d, 'spend_$c');
      spend += x;
      final noise = c == 'influencer'
          ? rng.range(-0.3, 0.3)
          : rng.range(-0.1, 0.1);
      var n = 0.0;
      for (final sg in segments) {
        final fit = sg == seg ? 1.0 : 1 / 3;
        var e = _effect(conditions, c, sg, round) * fit;
        if (c == 'influencer' && round == _viralRound(conditions)) {
          e *= sg == 'genz' ? 1.6 : 0.8;
        }
        if (c == 'marketplace' && sale) e *= 2;
        final priceEffect =
            math.pow(price / refPrice, -elasticity[sg]!).toDouble();
        n += e * halfSat / lakh * math.log(1 + x / halfSat) * priceEffect;
      }
      n = (n * (1 + noise)).roundToDouble();
      newBy[c] = n;
      newTotal += n;
      if (c == 'marketplace' && sale) saleNew = n / 2;
    }

    // Discount-led months bring in customers who renew less often.
    final retention = retentionFor(seg, listPrice) - (sale ? 0.02 : 0);
    final retained = (d0(s['active']) * retention).roundToDouble();
    final active = retained + newTotal;
    final revenue = active * price;
    final contribution = active * (price - variableCost);
    final profit = contribution - spend - fixedCosts;
    final cac = newTotal > 0 ? spend / newTotal : 0.0;
    final ltv = (listPrice - variableCost) / (1 - retention);
    final ltvCac = cac > 0 ? ltv / cac : 0.0;

    s['active'] = active;
    s['cumProfit'] = d0(s['cumProfit']) + profit;
    s['lastPrice'] = listPrice;
    s['lastSpend'] = {for (final c in channels) c: numOf(d, 'spend_$c')};
    s['lastNew'] = newBy;

    final metrics = <String, double>{
      'newCustomers': newTotal,
      'cac': cac,
      'ltvCac': double.parse(ltvCac.toStringAsFixed(2)),
      'activeCustomers': active,
      'profit': profit,
      'revenue': revenue,
      'retention': retention,
      'spend': spend,
      'cumulativeProfit': d0(s['cumProfit']),
      'ltv': ltv,
    };

    final ledger = <LedgerLine>[
      LedgerLine('Revenue (${formatInt(active)} packs × ${formatRupees(price)})',
          revenue,
          isTotal: true),
      LedgerLine('Product and shipping', -active * variableCost),
      LedgerLine('Contribution', contribution, isTotal: true),
      for (final c in channels)
        if (numOf(d, 'spend_$c') > 0)
          LedgerLine(channelNames[c]!, -numOf(d, 'spend_$c')),
      LedgerLine('Fixed costs', -fixedCosts),
      LedgerLine('Profit', profit, isTotal: true),
    ];

    final best = channels.reduce((a, b) {
      double cpc(String c) => newBy[c]! > 0
          ? numOf(d, 'spend_$c') / newBy[c]!
          : double.infinity;
      return cpc(a) <= cpc(b) ? a : b;
    });
    final outcome = <FeedbackItem>[
      FeedbackItem('You acquired ${formatInt(newTotal)} customers at a CAC '
          'of ${formatRupees(cac)}; ${formatInt(retained)} existing '
          'subscribers renewed (${formatPercent(retention, decimals: 0)} '
          'retention).'),
      FeedbackItem('Your cheapest channel per customer was '
          '${channelNames[best]}.'),
      FeedbackItem('Profit was ${formatLakh(profit)}; LTV ÷ CAC is '
          '${ltvCac.toStringAsFixed(1)}.'),
    ];

    final concept = <FeedbackItem>[];
    for (final c in channels) {
      final x = numOf(d, 'spend_$c');
      if (x >= 450000) {
        final marginal =
            _effect(conditions, c, seg, round) / (1 + x / halfSat);
        concept.add(FeedbackItem(
            'At ${formatLakh(x)} on ${channelNames[c]!.toLowerCase()}, the '
            'last ₹1 L bought only about ${formatInt(marginal)} target '
            'customers. Diminishing returns mean spreading budget often '
            'beats concentrating it.',
            conceptId: 'channel-mix'));
        break;
      }
    }
    if (ltvCac < 1.5 && newTotal > 0) {
      concept.add(FeedbackItem(
          'Each customer costs ${formatRupees(cac)} but is expected to '
          'contribute ${formatRupees(ltv)} over their life. Growth at this '
          'ratio destroys value.',
          conceptId: 'cac-ltv'));
    }
    if (sale) {
      concept.add(FeedbackItem(
          'The sale brought about ${formatInt(saleNew)} extra customers at a '
          '20% lower price, and discount-acquired customers retain less '
          'well.',
          conceptId: 'cac-ltv'));
    }
    if (round == 1) {
      concept.add(FeedbackItem(
          'You targeted ${segmentNames[seg]!.toLowerCase()}. Targeting '
          'works when the channels you buy reach that segment efficiently '
          '— compare the research table.',
          conceptId: 'segmentation-targeting'));
    }
    if (concept.isEmpty) {
      concept.add(const FeedbackItem(
          'Allocate the next rupee to the channel with the lowest marginal '
          'cost per customer, not the lowest average.',
          conceptId: 'channel-mix'));
    }

    final messages = <StakeholderMessage>[];
    if (ltvCac < 1.5 && newTotal > 0) {
      messages.add(const StakeholderMessage('Ritika Bose', 'Founder',
          'Our investors flagged the CAC. We need to see a path to '
          'profitable growth.',
          subject: 'CAC concerns', urgent: true));
    }
    if (retention > 0.7) {
      messages.add(const StakeholderMessage('Customer care', 'Support',
          'Reviews are strong — subscribers love the product.',
          subject: 'Customer feedback'));
    }

    return RoundResult(
        state: s,
        metrics: metrics,
        ledger: ledger,
        outcome: outcome,
        concept: concept,
        messages: messages);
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
    final actual = result.metrics['newCustomers']!;
    if (predicted != null && actual > 0) {
      final gap = (predicted - actual) / actual;
      if (gap > 0.25) {
        out.add(const FeedbackItem(
            'You expected more customers than you got. Did you scale the '
            'pilot rates linearly with spend? Returns diminish.',
            conceptId: 'channel-mix'));
      } else if (gap < -0.25) {
        out.add(const FeedbackItem(
            'Acquisition beat your forecast. Which channel surprised you, and '
            'is it repeatable?'));
      }
    }
    final a = assumptions.toLowerCase();
    if (!a.contains('retention') &&
        !a.contains('repeat') &&
        !a.contains('ltv') &&
        !a.contains('lifetime')) {
      out.add(const FeedbackItem(
          'Your assumptions focus on acquisition. What do you expect about '
          'repeat purchase?',
          conceptId: 'cac-ltv'));
    }
    return out;
  }
}
