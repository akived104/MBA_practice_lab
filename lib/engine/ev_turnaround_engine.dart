import 'dart:math' as math;

import '../core/format.dart';
import '../core/seeded_random.dart';
import 'engine.dart';

/// "Turn Around the EV Maker", from the BizSim scope document.
///
/// The student is CEO of Volta Mobility, a fictional electric-scooter maker
/// with slowing sales, a cheaper competitor, rising battery costs, growing
/// inventory and limited working capital. Over five quarters they set
/// price, marketing, target segment, production, battery supplier and
/// purchase quantity, and capital allocation. Each function's decision
/// affects the others: a price cut lifts demand but cuts margin, more
/// production meets demand but ties up cash in stock.
///
/// The engine calculates every figure. Round events come from a bounded set
/// of templates (the Scenario Generation rules): the standard conditions
/// follow the scope document's Q1–Q5 arc, and the alternative conditions
/// draw the order and severity of the Q2–Q4 events from the seed. The
/// competitor reacts to the student's moves by fixed rules (the Market
/// Intelligence rules). Decision quality is scored every quarter on the
/// BizSim weights, so profit alone does not win.
class EvTurnaroundEngine extends ScenarioEngine {
  static const id = 'ev-turnaround';

  static const double startCash = 8 * crore;
  static const double creditLimit = 20 * crore;
  static const double creditLimitUnderPressure = 8 * crore;
  static const double supplierDues = 10 * crore;
  static const double fixedCosts = 5.5 * crore;
  static const double otherVarCost = 38000;
  static const double holdingPerScooter = 2500;
  static const double holdingPerPack = 800;
  static const double interestRate = 0.03;
  static const double emergencyFee = 0.06;
  static const double cashBuffer = 5 * crore;
  static const double startCapacity = 6000;
  static const double startCompetitorPrice = 95000;
  static const double fleetDealUnits = 3000;
  static const double fleetDealPrice = 82000;
  static const double fleetDealPenalty = 10000;

  static const packCost = {
    'domestic': 46000.0,
    'import': 38000.0,
    'dual': 42000.0,
  };

  /// Share of a battery order lost in a supplier disruption, by supplier.
  static const disruptionLoss = {
    'domestic': 0.2,
    'import': 0.6,
    'dual': 0.3,
  };

  static const segments = {
    'mass': (market: 36000.0, elasticity: 2.4, share: 0.12, compRatio: 1.0),
    'premium': (market: 9000.0, elasticity: 1.2, share: 0.18, compRatio: 1.3),
    'fleet': (market: 12000.0, elasticity: 1.7, share: 0.08, compRatio: 0.95),
  };

  static const projects = {
    'capacity': (cost: 12 * crore, label: 'Add a production line'),
    'rnd': (cost: 8 * crore, label: 'Longer-range battery (R&D)'),
    'service': (cost: 6 * crore, label: 'Service network for fleets'),
    'costdown': (cost: 9 * crore, label: 'Cost-down programme'),
  };

  @override
  String get scenarioId => id;
  @override
  String get version => '1.0.0';
  @override
  int get roundCount => 5;
  @override
  String get roundUnit => 'Quarter';
  @override
  String get predictionMetric => 'profit';
  @override
  MetricFormat get ledgerFormat => MetricFormat.crore;
  @override
  String get ledgerTitle => 'Quarterly profit and cash';

  @override
  List<MetricDef> get metrics => const [
        MetricDef('profit', 'Quarterly profit', MetricFormat.crore,
            headline: true),
        MetricDef('cash', 'Cash', MetricFormat.crore, headline: true),
        MetricDef('marketShare', 'Market share', MetricFormat.percent,
            headline: true,
            description: 'Your scooters sold ÷ the whole electric two-wheeler '
                'market this quarter.'),
        MetricDef('decisionQuality', 'Decision quality', MetricFormat.score,
            headline: true,
            description: 'Weighted score: financial 30%, market 20%, '
                'operations 20%, strategy 20%, risk 10%.'),
        MetricDef('inventory', 'Scooters in stock', MetricFormat.units,
            headline: true, higherIsBetter: false),
        MetricDef('revenue', 'Revenue', MetricFormat.crore),
        MetricDef('unitsSold', 'Scooters sold', MetricFormat.units),
        MetricDef('demand', 'Demand', MetricFormat.units),
        MetricDef('lostSales', 'Lost sales', MetricFormat.units,
            higherIsBetter: false),
        MetricDef('contributionMargin', 'Contribution margin',
            MetricFormat.percent),
        MetricDef('utilisation', 'Capacity utilisation', MetricFormat.percent),
        MetricDef('batteryPacks', 'Battery packs in stock', MetricFormat.units),
        MetricDef('competitorPrice', 'Competitor price', MetricFormat.rupees),
        MetricDef('satisfaction', 'Customer satisfaction', MetricFormat.score),
        MetricDef('brand', 'Brand strength', MetricFormat.score),
        MetricDef('debt', 'Debt', MetricFormat.crore, higherIsBetter: false),
        MetricDef('dqFinancial', 'Financial performance (30%)',
            MetricFormat.score),
        MetricDef('dqMarket', 'Market performance (20%)', MetricFormat.score),
        MetricDef('dqOperations', 'Operational efficiency (20%)',
            MetricFormat.score),
        MetricDef('dqStrategy', 'Strategic decision-making (20%)',
            MetricFormat.score),
        MetricDef('dqRisk', 'Risk management (10%)', MetricFormat.score),
        MetricDef('cumulativeProfit', 'Cumulative profit', MetricFormat.crore),
      ];

  @override
  List<String> get assumptions => [
        'Volta sells electric scooters in three segments a quarter: mass '
            'commuters (36,000 units, price elasticity 2.4), premium (9,000, '
            'elasticity 1.2) and delivery fleets (12,000, elasticity 1.7). '
            'The market shrinks 2% a quarter unless an event changes it.',
        'Your share of the chosen segment = base share × (your price ÷ '
            'rival price)^−elasticity × marketing lift × brand × customer '
            'satisfaction. Premium buyers compare you with rivals priced 30% '
            'above Zenith; fleets compare with rivals 5% below Zenith.',
        'Marketing has diminishing returns: lift = 1 + 30% × (1 − '
            'e^(−spend ÷ ₹1.5 Cr)). It also builds brand strength, which '
            'fades 3 points a quarter without it.',
        'Each scooter needs one battery pack. Packs cost ₹46,000 domestic, '
            '₹38,000 imported or ₹42,000 dual-sourced (6% more from Q2), '
            'arrive in the quarter you order them and are paid on arrival.',
        'Other variable costs are ₹38,000 a scooter; fixed costs are ₹5.5 Cr '
            'a quarter. Holding stock costs ₹2,500 per scooter and ₹800 per '
            'pack a quarter.',
        'Production is limited by capacity (6,000 a quarter) and by the '
            'battery packs you hold. Unsold scooters stay in stock.',
        'Fleet customers pay 60% on delivery and 40% the next quarter.',
        'Each capital project can be done once and takes effect next quarter: '
            'production line ₹12 Cr (+3,000 capacity), longer-range battery '
            '₹8 Cr (premium share ×1.3), fleet service network ₹6 Cr (fleet '
            'share ×1.4) or cost-down ₹9 Cr (−₹4,000 a scooter).',
        'If cash goes below zero, a ₹20 Cr credit line is drawn at 3% a '
            'quarter; beyond it, emergency funding costs a 6% fee. Spare '
            'cash above ₹5 Cr repays debt.',
        'The competitor, Zenith EV, reacts to you by fixed rules: if you '
            'undercut it and gain share, it cuts again; if you price far '
            'above it, it edges up.',
        'Demand varies by up to ±3% (seeded). The company, people and '
            'numbers are fictional teaching assumptions.',
      ];

  @override
  List<String> get orderOfEvents => const [
        'The quarter\'s event is applied (from a fixed set of templates)',
        'Interest is charged on last quarter\'s debt',
        'Battery packs arrive (a disruption cuts deliveries)',
        'Production is limited by capacity and packs',
        'Demand is set by price, rival price, marketing, brand and '
            'satisfaction',
        'Scooters are sold from stock; unmet demand is lost',
        'Costs are paid, the credit line covers any shortfall',
        'Zenith EV reacts to your price and share',
        'Decision quality is scored on the five BizSim dimensions',
      ];

  @override
  List<String> get debriefQuestions => const [
        'Which decision in one function created the biggest problem in '
            'another, and when did you notice?',
        'How did you respond to Zenith\'s price cut, and what did it do to '
            'your margin and to Zenith\'s next move?',
        'Was your battery supplier choice a bet or a hedge? What did the '
            'disruption cost you?',
        'In the demand surge, did capacity, batteries or cash limit you '
            'first?',
        'If your decision-quality score and your profit told different '
            'stories, which one would you trust, and why?',
      ];

  @override
  String get memoPrompt =>
      'Write a board memo (about 300 words) on the turnaround: what you '
      'changed, the trade-offs between pricing, operations, supply and cash, '
      'and what Volta should do in the next two quarters.';

  @override
  TransferQuestion get transfer => const TransferQuestion(
        situation: 'A solar-panel maker has three months of finished stock, '
            'a cheaper rival and a bank asking it to cut its overdraft. Sales '
            'want a 15% price cut to clear stock.',
        question: 'What should the CEO do first?',
        options: [
          'Cut price 15% across the board to win back share.',
          'Cut production to sell down stock, protect cash, and target price '
              'cuts at the segments most sensitive to price.',
          'Borrow more to fund a marketing campaign.',
          'Keep producing at full capacity to lower unit costs.',
        ],
        correctIndex: 1,
        explanation: 'The stock is cash tied up. Producing less releases it '
            'without giving away margin on every unit, and a targeted cut '
            'goes where elasticity is highest. A blanket cut, more debt or '
            'more output all deepen the cash problem.',
        prompt: 'Explain the link between inventory, cash and price in two '
            'or three sentences, using numbers if you can.',
      );

  // ----------------------------------------------------------- event plan

  /// Builds the quarter-by-quarter events. Standard conditions follow the
  /// scope document; alternative conditions draw the Q2–Q4 order and
  /// severities from the seed, within fixed bounds.
  List<Map<String, dynamic>> _eventPlan(String conditions, int seed) {
    if (conditions != 'alternative') {
      return [
        {'type': 'baseline'},
        {'type': 'competitorCut', 'size': 0.12},
        {'type': 'batteryDisruption', 'severity': 1.0},
        {'type': 'demandSurge', 'size': 1.35},
        {'type': 'cashPressure'},
      ];
    }
    final rng = SeededRandom(seed * 31 + 7919);
    final middle = <Map<String, dynamic>>[
      {
        'type': 'competitorCut',
        'size': (rng.range(0.08, 0.15) * 100).round() / 100
      },
      {
        'type': 'batteryDisruption',
        'severity': (rng.range(0.8, 1.2) * 10).round() / 10
      },
      {
        'type': 'demandSurge',
        'size': (rng.range(1.2, 1.4) * 100).round() / 100
      },
    ];
    // Seeded shuffle (Fisher–Yates).
    for (var i = middle.length - 1; i > 0; i--) {
      final j = (rng.nextDouble() * (i + 1)).floor();
      final t = middle[i];
      middle[i] = middle[j];
      middle[j] = t;
    }
    return [
      {'type': 'baseline'},
      ...middle,
      {'type': 'cashPressure'},
    ];
  }

  Map<String, dynamic> _event(SimState s, int round) {
    final plan = (s['events'] as List).cast<Map>();
    return plan[(round - 1).clamp(0, plan.length - 1)].cast<String, dynamic>();
  }

  int? _roundOf(SimState s, String type) {
    final plan = (s['events'] as List).cast<Map>();
    for (var i = 0; i < plan.length; i++) {
      if (plan[i]['type'] == type) return i + 1;
    }
    return null;
  }

  List<String> _done(SimState s) => (s['projects'] as List).cast<String>();

  double _costIndex(int round) => round >= 2 ? 1.06 : 1.0;

  double _otherVar(SimState s) =>
      otherVarCost - (_done(s).contains('costdown') ? 4000 : 0);

  // --------------------------------------------------------------- state

  @override
  SimState initialState(String conditions, int seed) => {
        'cash': startCash,
        'debt': 0.0,
        'receivables': 0.0,
        'capacity': startCapacity,
        'inventory': 3000.0,
        'packs': 1000.0,
        'brand': 50.0,
        'satisfaction': 70.0,
        'competitorPrice': startCompetitorPrice,
        'lastPrice': 105000.0,
        'lastSegment': 'mass',
        'lastShare': 0.062,
        'projects': <String>[],
        'cumProfit': 0.0,
        'events': _eventPlan(conditions, seed),
        'competitorMove': 'Zenith EV sells its comparable scooter at '
            '${formatRupees(startCompetitorPrice)}.',
      };

  @override
  Map<String, double> openingMetrics(SimState s) => {
        'profit': 0.4 * crore,
        'cash': d0(s['cash']),
        'marketShare': d0(s['lastShare']),
        'decisionQuality': 50,
        'inventory': d0(s['inventory']),
        'revenue': 35 * crore,
        'unitsSold': 3330,
        'competitorPrice': d0(s['competitorPrice']),
        'satisfaction': d0(s['satisfaction']),
        'brand': d0(s['brand']),
        'debt': 0,
        'batteryPacks': d0(s['packs']),
        'cumulativeProfit': 0,
      };

  // ----------------------------------------------------------- decisions

  @override
  List<DecisionSpec> decisionSpecs(SimState s, int round, String conditions) {
    final capacity = d0(s['capacity']);
    final done = _done(s);
    return [
      DecisionSpec(
        id: 'price',
        group: 'Marketing & sales',
        label: 'Price per scooter',
        help: 'Zenith EV charges ${formatRupees(d0(s['competitorPrice']))}. '
            'Your unit cost is about '
            '${formatRupees(_otherVar(s) + packCost['domestic']! * _costIndex(round))}.',
        kind: DecisionKind.slider,
        min: 70000,
        max: 160000,
        step: 1000,
        format: MetricFormat.rupees,
        defaultValue: d0(s['lastPrice']),
        concept: 'contribution-margin',
      ),
      const DecisionSpec(
        id: 'marketing',
        group: 'Marketing & sales',
        label: 'Marketing spend this quarter',
        help: 'Diminishing returns: the first ₹1.5 Cr does most of the work.',
        kind: DecisionKind.slider,
        min: 0,
        max: 5 * crore,
        step: 0.25 * crore,
        format: MetricFormat.crore,
        defaultValue: 1 * crore,
        concept: 'segmentation-targeting',
      ),
      DecisionSpec(
        id: 'segment',
        group: 'Marketing & sales',
        label: 'Target segment',
        help: 'Where you focus sales and positioning this quarter.',
        kind: DecisionKind.choice,
        options: const [
          ChoiceOption('mass', 'Mass commuters',
              '36,000 a quarter · very price-sensitive'),
          ChoiceOption('premium', 'Premium riders',
              '9,000 · less price-sensitive, want range and brand'),
          ChoiceOption('fleet', 'Delivery fleets',
              '12,000 · want service; pay 40% a quarter later'),
        ],
        defaultValue: strOf(s, 'lastSegment', 'mass'),
        concept: 'segmentation-targeting',
      ),
      DecisionSpec(
        id: 'production',
        group: 'Operations',
        label: 'Scooters to produce',
        help: 'Capacity ${formatInt(capacity)} a quarter. You have '
            '${formatInt(d0(s['inventory']))} scooters and '
            '${formatInt(d0(s['packs']))} battery packs in stock.',
        kind: DecisionKind.slider,
        min: 0,
        max: capacity,
        step: 250,
        format: MetricFormat.units,
        defaultValue: math.min(3000.0, capacity),
        concept: 'inventory-investment',
      ),
      const DecisionSpec(
        id: 'supplier',
        group: 'Supply chain',
        label: 'Battery supplier',
        help: 'Cheaper sources are riskier if supply is disrupted.',
        kind: DecisionKind.choice,
        options: [
          ChoiceOption('domestic', 'Domestic', '₹46,000 a pack · most reliable'),
          ChoiceOption('import', 'Imported', '₹38,000 a pack · least reliable'),
          ChoiceOption('dual', 'Dual-sourced', '₹42,000 a pack · balanced'),
        ],
        defaultValue: 'domestic',
        concept: 'safety-stock',
      ),
      const DecisionSpec(
        id: 'packs',
        group: 'Supply chain',
        label: 'Battery packs to buy',
        help: 'One pack per scooter. Packs are paid for on arrival.',
        kind: DecisionKind.slider,
        min: 0,
        max: 12000,
        step: 250,
        format: MetricFormat.units,
        defaultValue: 2000.0,
        concept: 'safety-stock',
      ),
      DecisionSpec(
        id: 'capital',
        group: 'Finance & strategy',
        label: 'Capital allocation',
        help: 'One project a quarter; each can be done once and takes '
            'effect next quarter.',
        kind: DecisionKind.choice,
        options: [
          const ChoiceOption('none', 'Hold cash', 'No investment'),
          for (final e in projects.entries)
            if (!done.contains(e.key))
              ChoiceOption(e.key, e.value.label, formatCrore(e.value.cost)),
        ],
        defaultValue: 'none',
        concept: 'npv-capital-budgeting',
      ),
      if (_event(s, round)['type'] == 'cashPressure')
        DecisionSpec(
          id: 'fleetDeal',
          group: 'Finance & strategy',
          label: 'FastKart fleet contract',
          help: '${formatInt(fleetDealUnits)} scooters at '
              '${formatRupees(fleetDealPrice)}, paid after the quarter. '
              'A ${formatRupees(fleetDealPenalty)} penalty for each scooter '
              'you fail to deliver.',
          kind: DecisionKind.choice,
          options: const [
            ChoiceOption('decline', 'Decline'),
            ChoiceOption('accept', 'Accept'),
          ],
          defaultValue: 'decline',
          concept: 'growth-liquidity',
        ),
    ];
  }

  @override
  List<ValidationIssue> validate(
      SimState s, Decisions d, int round, String conditions) {
    final out = <ValidationIssue>[];
    final price = numOf(d, 'price');
    if (price < 70000 || price > 160000) {
      out.add(const ValidationIssue(
          Severity.error, 'Price must be between ₹70,000 and ₹1,60,000.',
          field: 'price'));
    }
    final mkt = numOf(d, 'marketing');
    if (mkt < 0 || mkt > 5 * crore) {
      out.add(const ValidationIssue(
          Severity.error, 'Marketing must be between ₹0 and ₹5 Cr.',
          field: 'marketing'));
    }
    if (!segments.containsKey(d['segment'])) {
      out.add(const ValidationIssue(Severity.error, 'Choose a target segment.',
          field: 'segment'));
    }
    final prod = numOf(d, 'production');
    if (prod < 0 || prod > d0(s['capacity'])) {
      out.add(ValidationIssue(Severity.error,
          'Production must be between 0 and ${formatInt(d0(s['capacity']))}.',
          field: 'production'));
    }
    if (!packCost.containsKey(d['supplier'])) {
      out.add(const ValidationIssue(Severity.error, 'Choose a supplier.',
          field: 'supplier'));
    }
    final packs = numOf(d, 'packs');
    if (packs < 0 || packs > 12000) {
      out.add(const ValidationIssue(
          Severity.error, 'Battery packs must be between 0 and 12,000.',
          field: 'packs'));
    }
    final cap = strOf(d, 'capital', 'none');
    if (cap != 'none' && (!projects.containsKey(cap) || _done(s).contains(cap))) {
      out.add(const ValidationIssue(Severity.error,
          'That project is not available.', field: 'capital'));
    }
    // Warnings only from here: they never block a round.
    if (prod > d0(s['packs']) + packs) {
      out.add(ValidationIssue(
          Severity.warning,
          'You plan ${formatInt(prod)} scooters but will have at most '
          '${formatInt(d0(s['packs']) + packs)} battery packs.'));
    }
    final unitCost = _otherVar(s) +
        (packCost[d['supplier']] ?? 46000) * _costIndex(round);
    if (price <= unitCost) {
      out.add(ValidationIssue(
          Severity.warning,
          'Your price is at or below the unit cost of about '
          '${formatRupees(unitCost)}: each scooter loses money.'));
    }
    if (cap != 'none' && projects.containsKey(cap)) {
      final cost = projects[cap]!.cost;
      if (cost > d0(s['cash'])) {
        out.add(ValidationIssue(
            Severity.warning,
            'The project costs ${formatCrore(cost)} and you hold '
            '${formatCrore(d0(s['cash']))}: the credit line will fund the gap.'));
      }
    }
    return out;
  }

  // --------------------------------------------------------------- brief

  @override
  RoundBrief roundBrief(SimState s, int round, String conditions) {
    final ev = _event(s, round);
    final type = ev['type'] as String;
    final comp = d0(s['competitorPrice']);
    final evidence = <EvidenceDoc>[
      EvidenceDoc(
        id: 'dashboard',
        code: 'DASH',
        title: 'Business dashboard',
        type: 'Report',
        body: 'Position at the start of the quarter.',
        table: [
          ['Item', 'Value'],
          ['Cash', formatCrore(d0(s['cash']))],
          ['Debt', formatCrore(d0(s['debt']))],
          ['Receivables (fleet)', formatCrore(d0(s['receivables']))],
          ['Scooters in stock', formatInt(d0(s['inventory']))],
          ['Battery packs', formatInt(d0(s['packs']))],
          ['Capacity a quarter', formatInt(d0(s['capacity']))],
          ['Last price', formatRupees(d0(s['lastPrice']))],
          ['Market share last quarter', formatPercent(d0(s['lastShare']))],
          ['Brand strength', '${d0(s['brand']).round()}/100'],
          ['Customer satisfaction', '${d0(s['satisfaction']).round()}/100'],
          ['Projects done',
            _done(s).isEmpty ? 'None' : _done(s).map((p) => projects[p]!.label).join(', ')],
        ],
      ),
      EvidenceDoc(
        id: 'intel',
        code: 'MKT',
        title: 'Market intelligence: Zenith EV',
        type: 'Market information',
        body: 'Latest signal: ${s['competitorMove']} Premium rivals sell at about '
            '${formatRupees(comp * 1.3)}, fleet specialists at about '
            '${formatRupees(comp * 0.95)}.',
      ),
      EvidenceDoc(
        id: 'quotes',
        code: 'SUP',
        title: 'Battery supplier quotes',
        type: 'Supplier data',
        body: 'Prices per pack this quarter, paid on arrival.',
        table: [
          ['Supplier', 'Price', 'Reliability'],
          ['Domestic', formatRupees(packCost['domestic']! * _costIndex(round)), 'High'],
          ['Imported', formatRupees(packCost['import']! * _costIndex(round)), 'Low'],
          ['Dual-sourced', formatRupees(packCost['dual']! * _costIndex(round)), 'Medium'],
        ],
      ),
    ];
    final messages = <StakeholderMessage>[];
    final headlines = <String>[];
    var title = 'Baseline: understand the business';
    var situation = 'You have just become CEO of Volta Mobility, a Pune '
        'electric-scooter maker. Sales are slowing, Zenith EV is cheaper, '
        'battery costs are rising, ${formatInt(d0(s['inventory']))} unsold '
        'scooters sit in the warehouse and cash is '
        '${formatCrore(d0(s['cash']))}. Your mission: improve profitability '
        'over five quarters without running out of cash.';
    var tests = 'Whether you can read the business across functions before '
        'acting.';
    messages.add(const StakeholderMessage('Priya Menon', 'CFO',
        'We are carrying a lot of stock. Every scooter in the warehouse is '
        'cash we cannot use.',
        subject: 'Stock and cash'));
    switch (type) {
      case 'competitorCut':
        final pct = ((ev['size'] as num) * 100).round();
        title = 'Zenith EV cuts its price';
        situation = 'Zenith EV has cut its price by $pct% to '
            '${formatRupees(comp * (1 - (ev['size'] as num)))}. Dealers say '
            'mass-market buyers are switching. Do you match, reposition or '
            'hold your margin?';
        tests = 'Pricing and marketing strategy under competition.';
        headlines.add('Zenith EV slashes scooter prices by $pct%');
        messages.add(const StakeholderMessage('Arjun Rao', 'CMO',
            'Dealers want us to match Zenith. I would rather spend on '
            'marketing and move up-market.',
            subject: 'Zenith price cut', urgent: true));
      case 'batteryDisruption':
        final loss = {
          for (final e in disruptionLoss.entries)
            e.key: (e.value * (ev['severity'] as num)).clamp(0, 0.9)
        };
        title = 'Battery supply disruption';
        situation = 'A fire at a cell plant has disrupted battery supply. '
            'Expected delivery losses on this quarter\'s orders: domestic '
            '${formatPercent(loss['domestic']!, decimals: 0)}, imported '
            '${formatPercent(loss['import']!, decimals: 0)}, dual-sourced '
            '${formatPercent(loss['dual']!, decimals: 0)}. Spot prices are '
            '10% higher.';
        tests = 'Supply chain risk and inventory decisions.';
        headlines.add('Cell plant fire hits EV battery supplies');
        messages.add(const StakeholderMessage('Kavita Shah', 'COO',
            'Without packs the line stops. Order more than we need, or '
            'switch suppliers, but decide now.',
            subject: 'Battery shortage', urgent: true));
      case 'demandSurge':
        final pct = (((ev['size'] as num) - 1) * 100).round();
        title = 'Unexpected demand surge';
        situation = 'A new state EV subsidy has lifted demand across every '
            'segment by about $pct% this quarter. Capacity is '
            '${formatInt(d0(s['capacity']))} scooters and you hold '
            '${formatInt(d0(s['packs']))} battery packs.';
        tests = 'Production and capacity planning.';
        headlines.add('EV subsidy sparks scooter rush');
        messages.add(const StakeholderMessage('Kavita Shah', 'COO',
            'We can run the line flat out if we have the batteries. Tell me '
            'how many to build.',
            subject: 'Surge plan'));
      case 'cashPressure':
        title = 'Cash pressure and an expansion opportunity';
        situation = 'The bank is cutting the credit line to '
            '${formatCrore(creditLimitUnderPressure)}, and '
            '${formatCrore(supplierDues)} of supplier dues must be paid this '
            'quarter. At the same time FastKart offers a contract for '
            '${formatInt(fleetDealUnits)} scooters at '
            '${formatRupees(fleetDealPrice)}, paid after the quarter.';
        tests = 'Financial and strategic choices under a cash constraint.';
        headlines.add('Banks tighten lending to EV start-ups');
        messages.add(const StakeholderMessage('Priya Menon', 'CFO',
            'The FastKart deal looks profitable, but it pays late and we '
            'must fund the scooters now. Check the cash first.',
            subject: 'Bank and FastKart', urgent: true));
        messages.add(const StakeholderMessage('Vikram Desai', 'Chair',
            'The board wants a clear plan for the business after this '
            'quarter, not just survival.',
            subject: 'Board expectations'));
    }
    return RoundBrief(
        title: title,
        situation: situation,
        tests: tests,
        evidence: evidence,
        messages: messages,
        headlines: headlines);
  }

  // ------------------------------------------------------------ simulate

  @override
  RoundResult simulate(
      SimState before, Decisions d, int round, String conditions, int seed) {
    final s = cloneState(before);
    final rng = SeededRandom(seed * 13 + round * 7907);
    final noise = rng.range(-0.03, 0.03);
    final ev = _event(s, round);
    final type = ev['type'] as String;

    final done = [..._done(s)];

    final price = numOf(d, 'price', 105000);
    final marketing = numOf(d, 'marketing');
    final segment = strOf(d, 'segment', 'mass');
    final plannedProd = numOf(d, 'production');
    final supplier = strOf(d, 'supplier', 'domestic');
    final ordered = numOf(d, 'packs');
    final capital = strOf(d, 'capital', 'none');
    final fleetDeal = type == 'cashPressure' &&
        strOf(d, 'fleetDeal', 'decline') == 'accept';

    // Event effects.
    var comp = d0(s['competitorPrice']);
    if (type == 'competitorCut') comp *= 1 - (ev['size'] as num);
    final surge = type == 'demandSurge' ? (ev['size'] as num).toDouble() : 1.0;
    final disruption = type == 'batteryDisruption'
        ? (disruptionLoss[supplier]! * (ev['severity'] as num)).clamp(0.0, 0.9)
        : 0.0;
    final spot = type == 'batteryDisruption' ? 1.10 : 1.0;
    final limit =
        type == 'cashPressure' ? creditLimitUnderPressure : creditLimit;

    // Finance: interest on opening debt, collections.
    final interest = d0(s['debt']) * interestRate;
    final collections = d0(s['receivables']);

    // Supply and production.
    final packPrice = packCost[supplier]! * _costIndex(round) * spot;
    final delivered = (ordered * (1 - disruption)).roundToDouble();
    final packsCost = delivered * packPrice;
    final packsAvail = d0(s['packs']) + delivered;
    final capacity = d0(s['capacity']);
    final production =
        [plannedProd, capacity, packsAvail].reduce(math.min).roundToDouble();
    final varCost = _otherVar(s);
    final productionCost = production * varCost;
    final packsLeft = packsAvail - production;
    var available = d0(s['inventory']) + production;

    // Demand.
    final seg = segments[segment]!;
    final rival = comp * seg.compRatio;
    var share = seg.share * math.pow(price / rival, -seg.elasticity);
    final lift = 1 + 0.30 * (1 - math.exp(-marketing / (1.5 * crore)));
    final brand = d0(s['brand']);
    final sat = d0(s['satisfaction']);
    share *= lift *
        math.sqrt(brand / 50) *
        (0.8 + 0.4 * sat / 100) /
        1.08;
    if (segment == 'premium' && done.contains('rnd')) share *= 1.3;
    if (segment == 'fleet' && done.contains('service')) share *= 1.4;
    share = share.clamp(0.0, 0.6);
    final marketDecline = math.pow(0.98, round - 1).toDouble();
    final segMarket = seg.market * marketDecline * surge;
    final totalMarket =
        segments.values.fold<double>(0, (a, x) => a + x.market) *
            marketDecline *
            surge;
    final demand = (segMarket * share * (1 + noise)).roundToDouble();

    // Fleet contract (Q5) is served first.
    var dealUnits = 0.0, shortfall = 0.0;
    if (fleetDeal) {
      dealUnits = math.min(fleetDealUnits, available);
      shortfall = fleetDealUnits - dealUnits;
      available -= dealUnits;
    }
    final sold = math.min(demand, available);
    final lost = demand - sold;
    final endInventory = available - sold;

    // Revenue and cash.
    final retailRevenue = sold * price;
    final dealRevenue = dealUnits * fleetDealPrice;
    final penalty = shortfall * fleetDealPenalty;
    final revenue = retailRevenue + dealRevenue;
    final fleetLater = segment == 'fleet' ? retailRevenue * 0.4 : 0.0;
    final cashIn = retailRevenue - fleetLater + collections;
    final unitCost = varCost + packPrice;
    final cogs = (sold + dealUnits) * unitCost;
    final holding =
        endInventory * holdingPerScooter + packsLeft * holdingPerPack;
    final capex = capital == 'none' ? 0.0 : projects[capital]!.cost;
    final dues = type == 'cashPressure' ? supplierDues : 0.0;
    final profit =
        revenue - cogs - marketing - fixedCosts - holding - interest - penalty;

    var cash = d0(s['cash']) +
        cashIn -
        packsCost -
        productionCost -
        marketing -
        fixedCosts -
        holding -
        interest -
        penalty -
        capex -
        dues;
    var debt = d0(s['debt']);
    var emergency = 0.0;
    if (cash < 0) {
      final draw = math.min(-cash, math.max(0.0, limit - debt));
      debt += draw;
      cash += draw;
      if (cash < 0) {
        emergency = -cash;
        debt += emergency * (1 + emergencyFee);
        cash = 0;
      }
    } else if (debt > limit) {
      // The bank cut the line: the excess must be repaid now.
      final repay = math.min(debt - limit, cash);
      debt -= repay;
      cash -= repay;
    }
    if (cash > cashBuffer && debt > 0) {
      final repay = math.min(cash - cashBuffer, debt);
      debt -= repay;
      cash -= repay;
    }

    // Brand and satisfaction.
    var newBrand = brand + 10 * (1 - math.exp(-marketing / (1.5 * crore))) - 3;
    var newSat = sat;
    final served = demand <= 0 ? 1.0 : sold / demand;
    if (served < 0.9) newSat -= 8;
    if (shortfall > 0) newSat -= 5;
    if (price > rival * 1.25) newSat -= 2;
    newBrand = newBrand.clamp(20.0, 95.0);
    newSat = newSat.clamp(20.0, 95.0);

    final marketShare = totalMarket <= 0 ? 0.0 : (sold + dealUnits) / totalMarket;
    final prevShare = d0(s['lastShare']);

    // Market intelligence rules: how Zenith reacts for next quarter.
    String move;
    var nextComp = comp;
    if (price < comp && marketShare > prevShare + 0.005) {
      nextComp = comp * 0.95;
      move = 'You undercut Zenith EV and gained share, so it will cut its '
          'price a further 5% to ${formatRupees(nextComp)} next quarter.';
    } else if (price > comp * 1.15) {
      nextComp = comp * 1.03;
      move = 'Your price is well above Zenith EV\'s, so it will raise its '
          'price 3% to ${formatRupees(nextComp)} next quarter.';
    } else {
      move = 'Zenith EV will hold its price at ${formatRupees(comp)} next '
          'quarter.';
    }
    if (type == 'competitorCut') {
      move = 'Zenith EV cut its price to ${formatRupees(comp)} this quarter. '
          '$move';
    }

    // Decision quality on the BizSim dimensions (0–100 each).
    double clamp01(num v) => v.clamp(0, 1).toDouble();
    final margin = revenue <= 0 ? 0.0 : (revenue - cogs) / revenue;
    final profitMargin = revenue <= 0 ? -1.0 : profit / revenue;
    final dqFinancial = 100 *
        (0.35 * clamp01((margin - 0.05) / 0.25) +
            0.35 * clamp01((profitMargin + 0.15) / 0.25) +
            0.3 * clamp01((cash - 0.5 * debt) / cashBuffer));
    final dqMarket = 100 *
        (0.6 * served + 0.4 * clamp01(0.5 + (marketShare - prevShare) / 0.02));
    final util = capacity <= 0 ? 0.0 : production / capacity;
    final utilScore = util >= 0.7 && util <= 0.95
        ? 1.0
        : util < 0.7
            ? util / 0.7
            : 0.8;
    final cover = endInventory / math.max(sold, 1);
    final coverScore = cover <= 0.5 ? 1.0 : clamp01(1 - (cover - 0.5) / 1.5);
    final packIdle = packsLeft > capacity ? 0.15 : 0.0;
    final dqOperations =
        100 * clamp01(0.5 * utilScore + 0.5 * coverScore - packIdle);
    final fit = switch (segment) {
      'mass' => price <= comp * 1.08
          ? (margin >= 0.10 ? 1.0 : 0.5)
          : 0.5,
      'premium' =>
        (done.contains('rnd') || newBrand >= 60) && price >= comp * 1.15
            ? 1.0
            : 0.4,
      _ => done.contains('service') ? 1.0 : 0.4,
    };
    final mktRatio = revenue <= 0 ? 1.0 : marketing / revenue;
    final mktScore = mktRatio <= 0.06
        ? 1.0
        : mktRatio <= 0.12
            ? 0.6
            : 0.2;
    final capScore = switch (capital) {
      'none' => 0.6,
      _ when type == 'cashPressure' => 0.3,
      'capacity' => (_roundOf(s, 'demandSurge') ?? 0) >= round ? 1.0 : 0.6,
      _ => 0.8,
    };
    final dqStrategy = 100 * (0.5 * fit + 0.25 * mktScore + 0.25 * capScore);
    var risk = clamp01(cash / cashBuffer);
    if (emergency > 0) risk = 0;
    final disruptionRound = _roundOf(s, 'batteryDisruption') ?? 99;
    if (supplier == 'import') risk -= round >= disruptionRound ? 0.3 : 0.15;
    if (fleetDeal && shortfall > 0) risk -= 0.4;
    final dqRisk = 100 * clamp01(risk);
    final decisionQuality = 0.3 * dqFinancial +
        0.2 * dqMarket +
        0.2 * dqOperations +
        0.2 * dqStrategy +
        0.1 * dqRisk;

    s['cash'] = cash;
    s['debt'] = debt;
    s['receivables'] = fleetLater + dealRevenue;
    s['inventory'] = endInventory;
    s['packs'] = packsLeft;
    s['brand'] = newBrand;
    s['satisfaction'] = newSat;
    s['competitorPrice'] = nextComp;
    s['competitorMove'] = move;
    s['lastPrice'] = price;
    s['lastSegment'] = segment;
    s['lastShare'] = marketShare;
    s['cumProfit'] = d0(s['cumProfit']) + profit;
    // The project takes effect from next quarter.
    if (capital != 'none') {
      s['projects'] = [...done, capital];
      if (capital == 'capacity') s['capacity'] = capacity + 3000;
      if (capital == 'rnd') s['satisfaction'] = (newSat + 4).clamp(20.0, 95.0);
      if (capital == 'service') {
        s['satisfaction'] = (newSat + 6).clamp(20.0, 95.0);
      }
    }

    final metrics = <String, double>{
      'profit': profit,
      'cash': cash,
      'marketShare': marketShare,
      'decisionQuality': decisionQuality,
      'inventory': endInventory,
      'revenue': revenue,
      'unitsSold': sold + dealUnits,
      'demand': demand,
      'lostSales': lost,
      'contributionMargin': margin,
      'utilisation': util,
      'batteryPacks': packsLeft,
      'competitorPrice': comp,
      'satisfaction': newSat,
      'brand': newBrand,
      'debt': debt,
      'dqFinancial': dqFinancial,
      'dqMarket': dqMarket,
      'dqOperations': dqOperations,
      'dqStrategy': dqStrategy,
      'dqRisk': dqRisk,
      'cumulativeProfit': d0(s['cumProfit']),
      'production': production,
      'packsDelivered': delivered,
      'emergencyFunding': emergency,
    };

    final ledger = <LedgerLine>[
      LedgerLine('Revenue (${formatInt(sold + dealUnits)} scooters)', revenue,
          isTotal: true),
      LedgerLine('Cost of scooters sold (${formatRupees(unitCost)} each)',
          -cogs),
      LedgerLine('Marketing', -marketing),
      LedgerLine('Fixed costs', -fixedCosts),
      LedgerLine('Holding stock', -holding),
      if (interest > 0) LedgerLine('Interest', -interest),
      if (penalty > 0) LedgerLine('FastKart penalty', -penalty),
      LedgerLine('Profit', profit, isTotal: true),
      LedgerLine('Cash change (incl. stock built, capex, dues, credit)',
          cash - d0(before['cash'])),
      LedgerLine('Cash at quarter end', cash, isTotal: true),
    ];

    final outcome = <FeedbackItem>[
      FeedbackItem('You sold ${formatInt(sold + dealUnits)} scooters '
          '(demand ${formatInt(demand)}) at ${formatRupees(price)}, for '
          '${formatCrore(revenue)} revenue and ${formatCrore(profit)} profit. '
          'Market share: ${formatPercent(marketShare)}.'),
      FeedbackItem('You built ${formatInt(production)} scooters'
          '${production < plannedProd ? ' (planned ${formatInt(plannedProd)}; ${packsAvail < plannedProd ? 'not enough battery packs' : 'capacity limit'})' : ''}. '
          '${formatInt(delivered)} of ${formatInt(ordered)} packs arrived. '
          'Stock is now ${formatInt(endInventory)} scooters and '
          '${formatInt(packsLeft)} packs.'),
      FeedbackItem('Cash ended at ${formatCrore(cash)} with debt of '
          '${formatCrore(debt)}.'),
      FeedbackItem('Decision quality ${decisionQuality.round()}/100: '
          'financial ${dqFinancial.round()}, market ${dqMarket.round()}, '
          'operations ${dqOperations.round()}, strategy ${dqStrategy.round()}, '
          'risk ${dqRisk.round()}.'),
      FeedbackItem('Market intelligence: $move'),
    ];
    if (lost > 0) {
      outcome.add(FeedbackItem('${formatInt(lost)} scooters of demand were '
          'lost because you had nothing to sell.'));
    }
    if (emergency > 0) {
      outcome.add(FeedbackItem('The credit line ran out: '
          '${formatCrore(emergency)} of emergency funding cost a '
          '${formatPercent(emergencyFee, decimals: 0)} fee.'));
    }

    final concept = <FeedbackItem>[];
    if (endInventory > sold) {
      concept.add(FeedbackItem(
          'You hold more scooters (${formatInt(endInventory)}) than you sold '
          'this quarter. At ${formatRupees(unitCost)} each that is '
          '${formatCrore(endInventory * unitCost)} of cash tied up in stock.',
          conceptId: 'inventory-investment'));
    }
    if (price < d0(before['lastPrice']) - 500) {
      concept.add(FeedbackItem(
          'Your price cut lowered contribution to '
          '${formatRupees(price - unitCost)} a scooter. A cut only pays if '
          'volume rises by more than the margin falls.',
          conceptId: 'contribution-margin'));
    }
    if (disruption > 0) {
      concept.add(FeedbackItem(
          'The disruption cut your ${supplier == 'dual' ? 'dual-sourced' : supplier} '
          'deliveries by ${formatPercent(disruption, decimals: 0)}. '
          'Diversified or reliable supply costs more per pack but protects '
          'output.',
          conceptId: 'safety-stock'));
    }
    if (segment == 'fleet' && fleetLater > 0) {
      concept.add(FeedbackItem(
          '${formatCrore(fleetLater)} of fleet sales will be paid next '
          'quarter: profit now, cash later.',
          conceptId: 'profit-vs-cash'));
    }
    if (fleetDeal) {
      concept.add(FeedbackItem(
          'The FastKart contract added ${formatCrore(dealRevenue)} of revenue '
          'but no cash this quarter${shortfall > 0 ? ', and a ${formatCrore(penalty)} penalty for ${formatInt(shortfall)} undelivered scooters' : ''}.',
          conceptId: 'growth-liquidity'));
    }
    if (concept.isEmpty) {
      concept.add(const FeedbackItem(
          'Every function is linked here: price sets volume, volume sets '
          'production and battery needs, and stock and batteries use cash.',
          conceptId: 'segmentation-targeting'));
    }

    final messages = <StakeholderMessage>[];
    if (lost > 0) {
      messages.add(const StakeholderMessage('Arjun Rao', 'CMO',
          'Dealers ran out of scooters. Customers went to Zenith.'));
    }
    if (endInventory > 4000) {
      messages.add(const StakeholderMessage('Kavita Shah', 'COO',
          'The warehouse is full. We are paying to store scooters nobody has '
          'bought.'));
    }
    if (debt > 0) {
      messages.add(StakeholderMessage('Priya Menon', 'CFO',
          'We are now borrowing ${formatCrore(debt)} at 3% a quarter.'));
    }

    return RoundResult(
        state: s,
        metrics: metrics,
        ledger: ledger,
        outcome: outcome,
        concept: concept,
        messages: messages,
        warnings: [
          if (emergency > 0) 'Emergency funding was needed.',
        ]);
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
    if (predicted != null) {
      final gap = predicted - actual;
      if (gap > 2 * crore && (result.metrics['lostSales'] ?? 0) > 0) {
        out.add(const FeedbackItem(
            'Your forecast assumed you could sell what customers wanted, but '
            'you ran out of scooters. Check production and battery packs '
            'against demand.',
            conceptId: 'inventory-investment'));
      } else if (gap > 2 * crore) {
        out.add(const FeedbackItem(
            'Your profit forecast was optimistic. Which did you misjudge: '
            'demand at your price, unit cost, or fixed and holding costs?',
            conceptId: 'contribution-margin'));
      } else if (gap < -2 * crore) {
        out.add(const FeedbackItem(
            'Profit beat your forecast. Was that your reasoning, or the '
            'quarter\'s conditions?'));
      }
    }
    final a = assumptions.toLowerCase();
    if (!a.contains('cash') && (result.metrics['debt'] ?? 0) > 0) {
      out.add(const FeedbackItem(
          'You borrowed this quarter, but your assumptions did not mention '
          'cash. In this case every function\'s choice uses cash.',
          conceptId: 'profit-vs-cash'));
    }
    if ((result.metrics['dqFinancial'] ?? 0) >
            (result.metrics['dqRisk'] ?? 0) + 40) {
      out.add(const FeedbackItem(
          'Your financial score is far above your risk score: profit came '
          'with a thin cash buffer or an exposed supply choice.'));
    }
    return out;
  }
}
