import 'dart:math' as math;

import '../core/format.dart';
import '../core/seeded_random.dart';
import 'engine.dart';

/// "The Price–Volume Dilemma" — pricing, discounting and promotion.
///
/// Demand model (explicit scenario assumption, shown to students):
///   units = base × season × competitor × (effective price ÷ reference
///           price)^(−elasticity) × promotion lift × (1 ± 3% seeded noise)
/// Units sold are capped by monthly capacity. The customers' reference
/// price adapts after each month: new ref = 70% old ref + 30% effective
/// price, so deep discounts lower what customers expect to pay.
class PricingEngine extends ScenarioEngine {
  static const id = 'price-volume-dilemma';

  static const double baseDemand = 4000;
  static const double elasticity = 1.8;
  static const double baseUnitCost = 450;
  static const double fixedCosts = 400000;
  static const double capacity = 6000;
  static const double refAdapt = 0.3;

  static const promoSpend = {'none': 0.0, 'low': 100000.0, 'high': 250000.0};
  static const promoLift = {'none': 1.0, 'low': 1.06, 'high': 1.12};

  @override
  String get scenarioId => id;
  @override
  String get version => '1.1.0';
  @override
  int get roundCount => 4;
  @override
  String get roundUnit => 'Month';
  @override
  String get predictionMetric => 'profit';

  @override
  List<MetricDef> get metrics => const [
        MetricDef('profit', 'Monthly profit', MetricFormat.lakh,
            headline: true),
        MetricDef('units', 'Units sold', MetricFormat.units, headline: true),
        MetricDef('effectivePrice', 'Average selling price',
            MetricFormat.rupees,
            headline: true,
            description: 'List price after the temporary discount.'),
        MetricDef('contributionMargin', 'Contribution margin',
            MetricFormat.percent,
            headline: true,
            description: '(Price − variable cost) ÷ price.'),
        MetricDef('referencePrice', 'Customer reference price',
            MetricFormat.rupees,
            headline: true,
            description: 'The price customers have come to expect.'),
        MetricDef('revenue', 'Revenue', MetricFormat.lakh),
        MetricDef('contribution', 'Contribution', MetricFormat.lakh),
        MetricDef('promoSpend', 'Promotion spend', MetricFormat.lakh,
            higherIsBetter: false),
        MetricDef('lostSales', 'Lost sales (capacity)', MetricFormat.units,
            higherIsBetter: false),
        MetricDef('utilisation', 'Capacity utilisation', MetricFormat.percent),
        MetricDef('cumulativeProfit', 'Cumulative profit', MetricFormat.lakh),
      ];

  @override
  List<String> get assumptions => [
        'Base demand ${formatInt(baseDemand)} units a month when the price '
            'equals the customer reference price (₹1,000 at the start).',
        'Price elasticity of demand: ${elasticity.toStringAsFixed(1)} '
            '(a 1% higher price lowers units by about 1.8%).',
        'Variable cost ₹450 per unit at the start; fixed costs '
            '${formatLakh(fixedCosts)} a month.',
        'Temporary discounts apply to every unit sold that month.',
        'Promotion: low intensity costs ₹1.0 L and lifts demand 6%; high '
            'costs ₹2.5 L and lifts demand 12%.',
        'Capacity ${formatInt(capacity)} units a month; excess demand is '
            'lost.',
        'After each month the reference price moves 30% of the way towards '
            'the price customers actually paid.',
        'Demand varies by up to ±3% (seeded). These are teaching '
            'assumptions, not market estimates.',
      ];

  @override
  List<String> get orderOfEvents => const [
        'Market conditions for the month are set (season, competitor, costs)',
        'Effective price = list price × (1 − discount)',
        'Demand calculated from price relative to the reference price',
        'Promotion lift applied',
        'Units sold capped at capacity',
        'Contribution, promotion spend and fixed costs give profit',
        'Customer reference price updated for next month',
      ];

  @override
  List<String> get debriefQuestions => const [
        'Which month taught you the most about the price–volume trade-off, '
            'and why?',
        'How did your discounting affect the reference price, and what did '
            'that do to later months?',
        'When costs rose, did you pass them on? What evidence supported '
            'your choice?',
        'Where did capacity limit the value of a lower price or a promotion?',
      ];

  @override
  String get memoPrompt =>
      'Write a recommendation (about 300 words) for next quarter\'s pricing '
      'and promotion policy. Use the volume and contribution evidence from '
      'your decisions and state the assumptions it depends on.';

  @override
  TransferQuestion get transfer => const TransferQuestion(
        situation:
            'A boutique hotel sells rooms at ₹8,000 a night. Variable cost '
            'per occupied room is ₹2,000. The owner proposes a 25% '
            'weekday discount to "fill more rooms".',
        question: 'By roughly how much would weekday occupancy need to rise '
            'for the discount to keep contribution unchanged?',
        options: [
          'About 25%, the same as the discount.',
          'About 50%.',
          'About 14%.',
          'It does not matter, because more guests always means more profit.',
        ],
        correctIndex: 1,
        explanation:
            'Contribution per room falls from ₹6,000 to ₹4,000. To earn the '
            'same total contribution you need 6,000 ÷ 4,000 = 1.5× the rooms '
            '— a 50% increase. The lower the margin, the larger the volume '
            'increase a discount must create.',
        prompt: 'Explain the calculation and list two other things (beyond '
            'occupancy) the owner should consider before discounting.',
      );

  Map<int, Set<String>> _events(String c) => c == 'alternative'
      ? {
          1: {'stable'},
          2: {'costRise'},
          3: {'festival'},
          4: {'competitorCut'},
        }
      : {
          1: {'stable'},
          2: {'competitorCut'},
          3: {'costRise'},
          4: {'festival'},
        };

  bool _has(String c, int round, String e) =>
      _events(c)[round]?.contains(e) ?? false;

  double _costFor(String c, int round) {
    // Cost increases persist once they happen.
    final costRound = c == 'alternative' ? 2 : 3;
    if (round >= costRound) return c == 'alternative' ? 520 : 500;
    return baseUnitCost;
  }

  double _season(String c, int round) =>
      _has(c, round, 'festival') ? (c == 'alternative' ? 1.2 : 1.3) : 1.0;

  double _competitor(String c, int round) {
    // Competitor cuts persist.
    final cutRound = c == 'alternative' ? 4 : 2;
    if (round >= cutRound) return c == 'alternative' ? 0.8 : 0.85;
    return 1.0;
  }

  @override
  SimState initialState(String conditions, int seed) => {
        'refPrice': 1000.0,
        'lastPrice': 1000.0,
        'lastUnits': 4000.0,
        'lastContributionPerUnit': 550.0,
        'cumProfit': 0.0,
      };

  @override
  Map<String, double> openingMetrics(SimState s) => {
        'profit': 4000 * 550 - fixedCosts,
        'units': 4000,
        'effectivePrice': 1000,
        'contributionMargin': 0.55,
        'referencePrice': 1000,
        'revenue': 4000000,
        'contribution': 2200000,
        'promoSpend': 0,
        'lostSales': 0,
        'utilisation': 4000 / capacity,
        'cumulativeProfit': 0,
      };

  @override
  List<DecisionSpec> decisionSpecs(SimState s, int round, String conditions) =>
      [
        DecisionSpec(
          id: 'listPrice',
          label: 'List price per unit',
          help: 'Customers compare this with their reference price '
              '(currently ${formatRupees(d0(s['refPrice']))}).',
          kind: DecisionKind.slider,
          min: 700,
          max: 1400,
          step: 10,
          format: MetricFormat.rupees,
          defaultValue: d0(s['lastPrice']),
          concept: 'price-elasticity',
        ),
        const DecisionSpec(
          id: 'discount',
          unit: '%',
          label: 'Temporary discount this month',
          help: 'Applies to every unit sold this month. Raises volume now but '
              'lowers the price customers expect in future.',
          kind: DecisionKind.slider,
          min: 0,
          max: 30,
          step: 5,
          format: MetricFormat.number,
          defaultValue: 0.0,
          concept: 'reference-price',
        ),
        const DecisionSpec(
          id: 'promo',
          label: 'Promotion intensity',
          help: 'Advertising and in-store promotion.',
          kind: DecisionKind.choice,
          options: [
            ChoiceOption('none', 'None', 'No spend'),
            ChoiceOption('low', 'Low', '₹1.0 L · +6% demand'),
            ChoiceOption('high', 'High', '₹2.5 L · +12% demand'),
          ],
          defaultValue: 'none',
          concept: 'contribution-margin',
        ),
      ];

  @override
  List<ValidationIssue> validate(
      SimState s, Decisions d, int round, String conditions) {
    final out = <ValidationIssue>[];
    final price = numOf(d, 'listPrice');
    final disc = numOf(d, 'discount');
    if (price < 700 || price > 1400) {
      out.add(const ValidationIssue(
          Severity.error, 'List price must be between ₹700 and ₹1,400.',
          field: 'listPrice'));
    }
    if (disc < 0 || disc > 30) {
      out.add(const ValidationIssue(
          Severity.error, 'Discount must be between 0% and 30%.',
          field: 'discount'));
    }
    if (!promoSpend.containsKey(d['promo'])) {
      out.add(const ValidationIssue(Severity.error, 'Select a promotion level.',
          field: 'promo'));
    }
    final eff = price * (1 - disc / 100);
    final cost = _costFor(conditions, round);
    if (eff <= cost) {
      out.add(ValidationIssue(
          Severity.warning,
          'The effective price (${formatRupees(eff)}) is at or below '
          'variable cost (${formatRupees(cost)}): every unit sold loses money.'));
    }
    return out;
  }

  @override
  RoundBrief roundBrief(SimState s, int round, String conditions) {
    final cost = _costFor(conditions, round);
    final evidence = <EvidenceDoc>[
      EvidenceDoc(
        id: 'last',
        title: 'Last month\'s results',
        type: 'Report',
        body: 'Summary of the most recent month.',
        table: [
          ['Item', 'Value'],
          ['Average price paid', formatRupees(d0(s['lastPrice']))],
          ['Units sold', formatInt(d0(s['lastUnits']))],
          [
            'Contribution per unit',
            formatRupees(d0(s['lastContributionPerUnit']))
          ],
          ['Customer reference price', formatRupees(d0(s['refPrice']))],
          ['Cumulative profit', formatLakh(d0(s['cumProfit']))],
        ],
      ),
      const EvidenceDoc(
        id: 'tests',
        title: 'Historical price tests',
        type: 'Market information',
        body: 'Regional price tests from last year, at a reference price of '
            '₹1,000 with no promotion.',
        table: [
          ['Price', 'Monthly units (scaled)'],
          ['₹900', '4,830'],
          ['₹1,000', '4,000'],
          ['₹1,100', '3,370'],
          ['₹1,200', '2,880'],
        ],
      ),
      EvidenceDoc(
        id: 'costs',
        title: 'Cost sheet',
        type: 'Financial statement',
        body: 'Variable cost this month: ${formatRupees(cost)} per unit. '
            'Fixed costs: ${formatLakh(fixedCosts)}. Capacity: '
            '${formatInt(capacity)} units.',
      ),
    ];
    final messages = <StakeholderMessage>[];
    var title = 'A stable market';
    var situation =
        'Your kitchen-appliance brand, Ember, sells a mid-range electric '
        'kettle. The market is steady this month. Set price, discount and '
        'promotion.';
    var tests = 'Whether you understand contribution and elasticity.';
    if (_has(conditions, round, 'competitorCut')) {
      title = 'A competitor cuts price';
      situation = 'Brewline, your main competitor, has cut its price by 10%. '
          'Sales expects your volume to fall about '
          '${conditions == 'alternative' ? '20' : '15'}% at an unchanged '
          'price, and this will persist.';
      tests = 'Whether you respond to competition with margin in mind.';
      evidence.add(const EvidenceDoc(
        id: 'comp',
        title: 'Field report: Brewline price cut',
        type: 'Market information',
        body: 'Brewline is now at ₹900 at most retailers. Retail buyers are '
            'asking us whether we will match.',
      ));
      messages.add(const StakeholderMessage('Rohan Mehta', 'Sales director',
          'If we don\'t match Brewline we will lose shelf space. I recommend '
          'a 10% discount at least for this month.'));
    }
    if (_has(conditions, round, 'costRise')) {
      title = 'Input costs rise';
      situation = 'A component supplier has raised prices. Your variable '
          'cost rises to ${formatRupees(cost)} per unit from this month.';
      tests = 'Cost pass-through and margin protection.';
      messages.add(const StakeholderMessage('Neha Iyer', 'Finance',
          'Our unit margin has fallen. We should decide whether to pass this '
          'on, absorb it, or offset it elsewhere.'));
    }
    if (_has(conditions, round, 'festival')) {
      title = 'Festival season';
      situation = 'Festival demand is expected to be about '
          '${conditions == 'alternative' ? '20' : '30'}% above normal this '
          'month. Capacity remains ${formatInt(capacity)} units.';
      tests = 'Pricing when capacity binds.';
      messages.add(const StakeholderMessage('Rohan Mehta', 'Sales director',
          'Everyone else is running festival offers. A big discount will '
          'make sure we get our share.'));
      messages.add(const StakeholderMessage('Kavya Singh', 'Operations',
          'We cannot make more than 6,000 units this month, whatever the '
          'demand.'));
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
    final rng = SeededRandom(seed * 17 + round * 104729);
    final noise = rng.range(-0.03, 0.03);
    final listPrice = numOf(d, 'listPrice', 1000);
    final disc = numOf(d, 'discount') / 100;
    final promo = strOf(d, 'promo', 'none');
    final ref = d0(s['refPrice']);
    final cost = _costFor(conditions, round);
    final eff = listPrice * (1 - disc);

    final demand = baseDemand *
        _season(conditions, round) *
        _competitor(conditions, round) *
        math.pow(eff / ref, -elasticity) *
        promoLift[promo]! *
        (1 + noise);
    final demandUnits = demand.roundToDouble();
    final units = math.min(demandUnits, capacity);
    final lost = demandUnits - units;
    final revenue = units * eff;
    final contribution = units * (eff - cost);
    final spend = promoSpend[promo]!;
    final profit = contribution - spend - fixedCosts;
    final newRef = ref * (1 - refAdapt) + eff * refAdapt;

    final prevPrice = d0(s['lastPrice']);
    final prevUnits = d0(s['lastUnits']);
    final prevCpu = d0(s['lastContributionPerUnit']);

    s['refPrice'] = newRef;
    s['lastPrice'] = eff;
    s['lastUnits'] = units;
    s['lastContributionPerUnit'] = eff - cost;
    s['cumProfit'] = d0(s['cumProfit']) + profit;

    final metrics = <String, double>{
      'profit': profit,
      'units': units,
      'effectivePrice': eff,
      'contributionMargin': eff > 0 ? (eff - cost) / eff : 0,
      'referencePrice': newRef,
      'revenue': revenue,
      'contribution': contribution,
      'promoSpend': spend,
      'lostSales': lost,
      'utilisation': units / capacity,
      'cumulativeProfit': d0(s['cumProfit']),
      'unitCost': cost,
      'demand': demandUnits,
      'listPrice': listPrice,
      'discountPct': disc * 100,
    };

    final ledger = <LedgerLine>[
      LedgerLine('Revenue (${formatInt(units)} × ${formatRupees(eff)})',
          revenue,
          isTotal: true),
      LedgerLine('Variable costs (${formatInt(units)} × ${formatRupees(cost)})',
          -units * cost),
      LedgerLine('Contribution', contribution, isTotal: true),
      LedgerLine('Promotion spend', -spend),
      LedgerLine('Fixed costs', -fixedCosts),
      LedgerLine('Profit', profit, isTotal: true),
    ];

    final outcome = <FeedbackItem>[
      FeedbackItem('You sold ${formatInt(units)} units at an average of '
          '${formatRupees(eff)}, earning ${formatLakh(contribution)} '
          'contribution and ${formatLakh(profit)} profit.'),
      FeedbackItem('Volume changed by '
          '${formatSigned((units - prevUnits) / prevUnits * 100, (v) => '${v.toStringAsFixed(1)}%')} '
          'and price by '
          '${formatSigned((eff - prevPrice) / prevPrice * 100, (v) => '${v.toStringAsFixed(1)}%')} '
          'compared with last month.'),
      FeedbackItem('Customers\' reference price moved from '
          '${formatRupees(ref)} to ${formatRupees(newRef)}.'),
    ];
    if (lost > 0) {
      outcome.add(FeedbackItem('${formatInt(lost)} units of demand were lost '
          'because capacity was full.'));
    }

    final concept = <FeedbackItem>[];
    final newCpu = eff - cost;
    if (eff < prevPrice - 0.5 && newCpu > 0 && prevCpu > 0) {
      final required = prevCpu / newCpu - 1;
      final actual = (units - prevUnits) / prevUnits;
      concept.add(FeedbackItem(
          'Your price cut reduced contribution per unit from '
          '${formatRupees(prevCpu)} to ${formatRupees(newCpu)}. To earn the '
          'same total contribution, volume needed to rise '
          '${formatPercent(required, decimals: 0)}; it rose '
          '${formatPercent(actual, decimals: 0)}.',
          conceptId: 'contribution-margin'));
    }
    if (disc > 0) {
      concept.add(FeedbackItem(
          'Discounting lowered the reference price to ${formatRupees(newRef)}. '
          'Next month, the same list price will feel more expensive to '
          'customers and sell fewer units.',
          conceptId: 'reference-price'));
    }
    if (lost > 0 && (disc > 0 || promo != 'none')) {
      concept.add(const FeedbackItem(
          'Demand exceeded capacity, so the discount or promotion gave away '
          'margin on units you would have sold anyway. When capacity binds, '
          'price should ration demand rather than stimulate it.',
          conceptId: 'price-elasticity'));
    }
    if (promo != 'none') {
      final incrementalUnits = units - units / promoLift[promo]!;
      final incContribution = incrementalUnits * newCpu;
      concept.add(FeedbackItem(
          'The promotion added about ${formatInt(incrementalUnits)} units '
          'worth ${formatLakh(incContribution)} contribution against '
          '${formatLakh(spend)} spend.',
          conceptId: 'contribution-margin'));
    }
    if (_has(conditions, round, 'costRise') ||
        (_costFor(conditions, round) > baseUnitCost && round > 1)) {
      final optimal = cost * elasticity / (elasticity - 1);
      concept.add(FeedbackItem(
          'With elasticity of 1.8, the model\'s contribution-maximising price '
          'is about cost × 1.8 ÷ 0.8 = ${formatRupees(optimal)} at a stable '
          'reference price. Higher costs move it up.',
          conceptId: 'price-elasticity'));
    }
    if (concept.isEmpty) {
      concept.add(const FeedbackItem(
          'With elasticity above 1, revenue rises when price falls — but '
          'profit depends on contribution, which also depends on unit cost.',
          conceptId: 'price-elasticity'));
    }

    final messages = <StakeholderMessage>[];
    if (lost > 0) {
      messages.add(const StakeholderMessage('Kavya Singh', 'Operations',
          'We were sold out before the month ended. Retailers are '
          'complaining about empty shelves.'));
    }
    if (disc >= 0.2) {
      messages.add(const StakeholderMessage('Asha Varma', 'Brand manager',
          'Retailers are now advertising Ember as a discount brand. I am '
          'worried about what customers will expect to pay.'));
    }
    if (eff > ref * 1.08) {
      messages.add(const StakeholderMessage('Rohan Mehta', 'Sales director',
          'Retail buyers are pushing back on the price increase.'));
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
    final actual = result.metrics['profit']!;
    final disc = numOf(decisions, 'discount');
    if (predicted != null) {
      final gap = predicted - actual;
      if (gap > 150000 && disc > 0) {
        out.add(const FeedbackItem(
            'Your forecast assumed the extra volume from discounting would '
            'make up for the lower margin per unit. Check the volume increase '
            'the discount actually required.',
            conceptId: 'contribution-margin'));
      } else if (gap > 150000 && (result.metrics['lostSales'] ?? 0) > 0) {
        out.add(const FeedbackItem(
            'Your forecast did not allow for capacity: demand you cannot '
            'serve does not become profit.',
            conceptId: 'price-elasticity'));
      } else if (gap > 150000) {
        out.add(const FeedbackItem(
            'Your profit forecast was optimistic. Which part — price, volume '
            'or cost — did you misjudge?'));
      } else if (gap < -150000) {
        out.add(const FeedbackItem(
            'Profit beat your forecast. Was that your reasoning, or '
            'favourable conditions? Check the demand assumptions in the '
            'brief.'));
      }
    }
    if (assumptions.toLowerCase().contains('revenue') &&
        !assumptions.toLowerCase().contains('margin') &&
        !assumptions.toLowerCase().contains('contribution')) {
      out.add(const FeedbackItem(
          'Your assumptions focus on revenue. Consider stating what you '
          'expect to happen to contribution per unit as well.',
          conceptId: 'contribution-margin'));
    }
    return out;
  }
}
