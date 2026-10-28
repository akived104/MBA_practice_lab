import 'dart:math' as math;

import '../core/format.dart';
import '../core/seeded_random.dart';
import 'engine.dart';

/// "Growing Sales, Shrinking Cash" — the flagship working-capital scenario.
///
/// Order of events inside each month (fixed, so results are reproducible):
///  1. Financing: new borrowing is drawn or repayment is made.
///  2. Production: units are added to inventory at standard cost and the
///     supplier bill is booked as a payable due next month (or paid now if
///     the early-payment discount is taken).
///  3. Sales: units sold are limited by available inventory; credit sales
///     create receivables due after the chosen credit term.
///  4. Collections: receivables falling due are collected, net of the
///     bad-debt allowance for that credit term (written off).
///  5. Supplier payments: payables falling due are paid.
///  6. Operating payments: fixed costs are paid.
///  7. Interest: charged on the debt outstanding at the start of the month.
///  8. Insufficient-cash rule: any shortfall is first covered by an automatic
///     draw on the remaining credit facility (1% fee, added to debt). Any
///     remaining shortfall becomes an overdue payable carried to next month
///     with a 2% late fee.
class WorkingCapitalEngine extends ScenarioEngine {
  static const id = 'growing-sales-shrinking-cash';

  static const double price = 1000;
  static const double unitCost = 600;
  static const double fixedCosts = 300000;
  static const double facilityLimit = 1200000;
  static const double baseRate = 0.015;
  static const double altRate5 = 0.025;
  static const double baseDemand = 2400;
  static const double productionCapacity = 5000;
  static const double emergencyFee = 0.01;
  static const double lateFee = 0.02;
  static const double supplierDiscount = 0.02;
  static const double largeOrderUnits = 1500;
  static const double largeOrderPrice = 900;
  static const int largeOrderTermMonths = 3;
  static const double largeOrderBadDebt = 0.02;

  static const termMonths = {'net30': 1, 'net60': 2, 'net90': 3};
  static const termDemand = {'net30': 1.00, 'net60': 1.12, 'net90': 1.20};
  static const termBadDebt = {'net30': 0.01, 'net60': 0.02, 'net90': 0.04};
  static const termLabel = {
    'net30': '30 days',
    'net60': '60 days',
    'net90': '90 days'
  };

  @override
  String get scenarioId => id;
  @override
  String get version => '1.2.0';
  @override
  int get roundCount => 5;
  @override
  String get roundUnit => 'Month';
  @override
  String get ledgerTitle => 'Cash reconciliation';
  @override
  String get predictionMetric => 'cash';

  @override
  List<MetricDef> get metrics => const [
        MetricDef('cash', 'Closing cash', MetricFormat.lakh,
            headline: true, description: 'Cash in the bank at month end.'),
        MetricDef('profit', 'Monthly profit', MetricFormat.lakh,
            headline: true,
            description: 'Accrual profit: revenue minus cost of goods sold, '
                'fixed costs, interest, write-offs and fees.'),
        MetricDef('receivables', 'Receivables', MetricFormat.lakh,
            higherIsBetter: false,
            headline: true,
            description: 'Money customers owe for sales already made.'),
        MetricDef('inventoryUnits', 'Inventory', MetricFormat.units,
            higherIsBetter: false, headline: true),
        MetricDef('debt', 'Debt outstanding', MetricFormat.lakh,
            higherIsBetter: false, headline: true),
        MetricDef('headroom', 'Unused credit facility', MetricFormat.lakh),
        MetricDef('payables', 'Payables', MetricFormat.lakh,
            higherIsBetter: false),
        MetricDef('revenue', 'Revenue', MetricFormat.lakh),
        MetricDef('unitsSold', 'Units sold', MetricFormat.units),
        MetricDef('lostSales', 'Lost sales', MetricFormat.units,
            higherIsBetter: false),
        MetricDef('serviceLevel', 'Service level', MetricFormat.percent,
            description: 'Share of demand that could be filled from stock.'),
        MetricDef('cumulativeProfit', 'Cumulative profit', MetricFormat.lakh),
        MetricDef('dso', 'Days sales outstanding', MetricFormat.number,
            higherIsBetter: false,
            description: 'Receivables ÷ monthly revenue × 30.'),
      ];

  @override
  List<String> get assumptions => [
        'Selling price ${formatRupees(price)} per unit; standard production '
            'cost ${formatRupees(unitCost)} per unit; inventory is valued '
            'at weighted-average cost.',
        'Fixed operating costs ${formatLakh(fixedCosts)} paid every month.',
        'Base demand ${formatInt(baseDemand)} units a month on 30-day '
            'terms. Offering 60-day terms raises modeled demand by 12%, '
            '90-day terms by 20%. Demand varies by up to ±4% (seeded).',
        'Bad debts are written off when receivables fall due: 1% (30 days), '
            '2% (60 days), 4% (90 days).',
        'Supplier bills for production are due the following month.',
        'Credit facility up to ${formatLakh(facilityLimit)}; interest '
            '${formatPercent(baseRate)} a month on debt outstanding at the '
            'start of the month.',
        'Production capacity ${formatInt(productionCapacity)} units a month. '
            'Units produced are available to sell in the same month.',
        'If cash would go negative, the bank automatically draws the unused '
            'facility (1% fee). Any remaining shortfall becomes an overdue '
            'supplier payable with a 2% late fee.',
        'These are invented teaching assumptions, not industry benchmarks.',
      ];

  @override
  List<String> get orderOfEvents => const [
        'Borrowing drawn or repayment made',
        'Production booked into inventory; supplier bill raised',
        'Sales made from available inventory; credit terms set the due date',
        'Customer collections due this month received (less write-offs)',
        'Supplier payments due this month paid',
        'Fixed operating costs paid',
        'Interest paid on opening debt',
        'Automatic facility draw or overdue payable if cash is insufficient',
      ];

  @override
  List<String> get debriefQuestions => const [
        'In which month was the gap between profit and cash widest, and what '
            'caused it?',
        'Which of your assumptions about customer payments turned out to be '
            'wrong, and how did that change your financing needs?',
        'Was accepting (or declining) the large order the right call given '
            'the information you had at the time? Separate the decision from '
            'the outcome.',
        'How would you explain the early-payment discount decision to a CFO '
            'in terms of an annualised return?',
      ];

  @override
  String get memoPrompt =>
      'Write a recommendation (about 300 words) explaining your preferred '
      'credit, inventory and financing policy for next quarter, using '
      'evidence from your decisions and results.';

  @override
  TransferQuestion get transfer => const TransferQuestion(
        situation:
            'Kiran runs a software consultancy. Revenue has grown 40% this '
            'year and the income statement shows a healthy profit. Most new '
            'clients are large enterprises that pay invoices 75 days after '
            'month end. Salaries are paid monthly. Kiran is surprised the '
            'business is struggling to make payroll.',
        question: 'What is the most likely explanation, and what should Kiran '
            'examine first?',
        options: [
          'The business is unprofitable; Kiran should cut prices to win more '
              'clients.',
          'Growth on long payment terms has tied cash up in receivables; '
              'Kiran should examine the receivables aging and the timing gap '
              'between salary payments and collections.',
          'Payroll is too high; Kiran should cut salaries immediately.',
          'The accountant has made an error, because profitable businesses '
              'cannot run short of cash.',
        ],
        correctIndex: 1,
        explanation:
            'Profit is recognised when work is billed; cash arrives when '
            'clients pay. With costs paid monthly and collections at 75+ days, '
            'faster growth increases the cash tied up in receivables — the '
            'same mechanism as in the simulation, with services instead of '
            'inventory.',
        prompt: 'Explain the profit–cash gap in Kiran\'s business and name '
            'two policies (with their trade-offs) that would reduce it.',
      );

  Map<int, Set<String>> _events(String conditions) => conditions ==
          'alternative'
      ? {
          1: {'stable'},
          2: {'demandDip'},
          3: {'largeOrder'},
          4: {'paymentDelay', 'supplierDiscount'},
          5: {'rateRise', 'stabilize'},
        }
      : {
          1: {'stable'},
          2: {'largeOrder'},
          3: {'paymentDelay'},
          4: {'supplierDiscount'},
          5: {'stabilize'},
        };

  bool _has(String conditions, int round, String e) =>
      _events(conditions)[round]?.contains(e) ?? false;

  double _rateFor(String conditions, int round) =>
      _has(conditions, round, 'rateRise') ? altRate5 : baseRate;

  @override
  SimState initialState(String conditions, int seed) => {
        'cash': 1500000.0,
        'debt': 0.0,
        'invUnits': 3000.0,
        'invValue': 3000 * unitCost,
        'ar': [
          {'due': 1, 'amount': 1200000.0, 'rate': 0.0},
          {'due': 2, 'amount': 600000.0, 'rate': 0.0},
        ],
        'ap': [
          {'due': 1, 'amount': 600000.0},
          {'due': 2, 'amount': 400000.0},
        ],
        'equity': 4100000.0,
        'cumProfit': 0.0,
        'creditTerms': 'net30',
        'lastRevenue': 2400 * price,
      };

  double _sumList(SimState s, String key) => (s[key] as List)
      .fold<double>(0, (a, e) => a + d0((e as Map)['amount']));

  @override
  Map<String, double> openingMetrics(SimState s) {
    final ar = _sumList(s, 'ar');
    return {
      'cash': d0(s['cash']),
      'profit': 0,
      'receivables': ar,
      'inventoryUnits': d0(s['invUnits']),
      'debt': d0(s['debt']),
      'headroom': facilityLimit - d0(s['debt']),
      'payables': _sumList(s, 'ap'),
      'revenue': d0(s['lastRevenue']),
      'unitsSold': 2400,
      'lostSales': 0,
      'serviceLevel': 1,
      'cumulativeProfit': 0,
      'dso': ar / d0(s['lastRevenue']) * 30,
    };
  }

  @override
  List<DecisionSpec> decisionSpecs(SimState s, int round, String conditions) {
    final debt = d0(s['debt']);
    final headroom = math.max(0.0, facilityLimit - debt);
    return [
      const DecisionSpec(
        id: 'production',
        label: 'Units to produce',
        help: 'Each unit costs ₹600, billed by the supplier and payable next '
            'month. Units are available to sell this month.',
        kind: DecisionKind.slider,
        min: 0,
        max: productionCapacity,
        step: 100,
        format: MetricFormat.units,
        defaultValue: 2400.0,
        concept: 'inventory-investment',
      ),
      const DecisionSpec(
        id: 'creditTerms',
        label: 'Customer credit terms for new sales',
        help: 'Longer terms raise modeled demand but delay collections and '
            'increase bad debts.',
        kind: DecisionKind.choice,
        options: [
          ChoiceOption('net30', '30 days', 'Base demand · 1% bad debt'),
          ChoiceOption('net60', '60 days', '+12% demand · 2% bad debt'),
          ChoiceOption('net90', '90 days', '+20% demand · 4% bad debt'),
        ],
        defaultValue: 'net30',
        concept: 'receivables-cash-conversion',
      ),
      DecisionSpec(
        id: 'borrow',
        label: 'New borrowing',
        help: 'Drawn at the start of the month. Available: '
            '${formatLakh(headroom)}. Interest starts next month.',
        kind: DecisionKind.slider,
        min: 0,
        max: headroom,
        step: 50000,
        format: MetricFormat.lakh,
        defaultValue: 0.0,
        concept: 'liquidity-financing',
      ),
      DecisionSpec(
        id: 'repay',
        label: 'Debt repayment',
        help: 'Repaid at the start of the month. Outstanding: '
            '${formatLakh(debt)}.',
        kind: DecisionKind.slider,
        min: 0,
        max: debt,
        step: 50000,
        format: MetricFormat.lakh,
        defaultValue: 0.0,
        concept: 'liquidity-financing',
      ),
      if (_has(conditions, round, 'largeOrder'))
        const DecisionSpec(
          id: 'acceptLargeOrder',
          label: 'Accept the Vardhan Retail order?',
          help: '1,500 units at ₹900 each, payable in 90 days. Shipped from '
              'inventory left after regular customers are served.',
          kind: DecisionKind.toggle,
          defaultValue: false,
          concept: 'growth-liquidity',
        ),
      if (_has(conditions, round, 'supplierDiscount'))
        const DecisionSpec(
          id: 'takeDiscount',
          label: 'Pay this month\'s production bill now for a 2% discount?',
          help: 'Paying immediately instead of next month saves 2% of the '
              'production bill but uses cash this month.',
          kind: DecisionKind.toggle,
          defaultValue: false,
          concept: 'cost-of-trade-credit',
        ),
    ];
  }

  @override
  List<ValidationIssue> validate(
      SimState s, Decisions d, int round, String conditions) {
    final issues = <ValidationIssue>[];
    final debt = d0(s['debt']);
    final cash = d0(s['cash']);
    final production = numOf(d, 'production');
    final borrow = numOf(d, 'borrow');
    final repay = numOf(d, 'repay');
    if (production < 0 || production > productionCapacity) {
      issues.add(ValidationIssue(Severity.error,
          'Production must be between 0 and ${formatInt(productionCapacity)} units.',
          field: 'production'));
    }
    if (production % 1 != 0) {
      issues.add(const ValidationIssue(
          Severity.error, 'Production must be a whole number of units.',
          field: 'production'));
    }
    if (borrow < 0 || borrow > facilityLimit - debt + 0.5) {
      issues.add(ValidationIssue(Severity.error,
          'Borrowing cannot exceed the unused facility of ${formatLakh(facilityLimit - debt)}.',
          field: 'borrow'));
    }
    if (repay < 0 || repay > debt + 0.5) {
      issues.add(const ValidationIssue(
          Severity.error, 'You cannot repay more than the debt outstanding.',
          field: 'repay'));
    }
    if (repay > cash + 0.5) {
      issues.add(ValidationIssue(Severity.error,
          'Repayment cannot exceed opening cash of ${formatLakh(cash)}.',
          field: 'repay'));
    }
    if (borrow > 0 && repay > 0) {
      issues.add(const ValidationIssue(Severity.error,
          'Choose either new borrowing or a repayment in a month, not both.',
          field: 'borrow'));
    }
    if (!termMonths.containsKey(d['creditTerms'])) {
      issues.add(const ValidationIssue(
          Severity.error, 'Select a credit policy.',
          field: 'creditTerms'));
    }
    final available = d0(s['invUnits']) + production;
    final expectedDemand =
        baseDemand * (termDemand[d['creditTerms']] ?? 1.0) +
            (boolOf(d, 'acceptLargeOrder') ? largeOrderUnits : 0);
    if (available < expectedDemand * 0.95) {
      issues.add(ValidationIssue(
          Severity.warning,
          'Available stock (${formatInt(available)} units) may not cover '
          'expected orders of about ${formatInt(expectedDemand)} units.'));
    }
    if (boolOf(d, 'takeDiscount') &&
        production * unitCost * (1 - supplierDiscount) > cash + borrow) {
      issues.add(const ValidationIssue(
          Severity.warning,
          'Paying the production bill now would use more cash than you have '
          'at the start of the month.'));
    }
    return issues;
  }

  @override
  RoundBrief roundBrief(SimState s, int round, String conditions) {
    final ar = (s['ar'] as List).cast<Map>();
    final ap = (s['ap'] as List).cast<Map>();
    final evidence = <EvidenceDoc>[
      EvidenceDoc(
        id: 'balance',
        title: 'Opening position — Month $round',
        type: 'Financial statement',
        body: 'Management accounts at the start of the month.',
        table: [
          ['Item', 'Amount'],
          ['Cash', formatLakh(d0(s['cash']))],
          ['Receivables', formatLakh(_sumList(s, 'ar'))],
          [
            'Inventory',
            '${formatInt(d0(s['invUnits']))} units (${formatLakh(d0(s['invValue']))})'
          ],
          ['Payables', formatLakh(_sumList(s, 'ap'))],
          ['Debt', formatLakh(d0(s['debt']))],
          ['Unused facility', formatLakh(facilityLimit - d0(s['debt']))],
          ['Equity', formatLakh(d0(s['equity']))],
        ],
      ),
      EvidenceDoc(
        id: 'aging',
        title: 'Receivables collection schedule',
        type: 'Report',
        body: 'Amounts customers are contracted to pay, by month due. '
            'Bad-debt allowances are deducted when collected.',
        table: [
          ['Due', 'Amount'],
          ...(_groupByDue(ar).entries.map((e) => [
                e.key < round ? 'Overdue' : 'Month ${e.key}',
                formatLakh(e.value)
              ])),
          if (ar.isEmpty) ['—', formatLakh(0)],
        ],
      ),
      EvidenceDoc(
        id: 'payables',
        title: 'Supplier payment schedule',
        type: 'Report',
        body: 'Supplier bills and when they fall due.',
        table: [
          ['Due', 'Amount'],
          ...(_groupByDue(ap).entries.map((e) => [
                e.key < round ? 'Overdue' : 'Month ${e.key}',
                formatLakh(e.value)
              ])),
          if (ap.isEmpty) ['—', formatLakh(0)],
        ],
      ),
      EvidenceDoc(
        id: 'demand',
        title: 'Sales and demand notes',
        type: 'Market information',
        body: 'Sales team estimate: about ${formatInt(baseDemand)} units a '
            'month on 30-day terms. Distributors have said longer terms would '
            'win more orders (modeled at +12% for 60 days, +20% for 90 days). '
            'Current terms: ${termLabel[s['creditTerms']]}.',
      ),
      EvidenceDoc(
        id: 'bank',
        title: 'Credit facility letter',
        type: 'Email',
        body: 'Facility limit ${formatLakh(facilityLimit)}. Interest '
            '${formatPercent(_rateFor(conditions, round))} per month on the '
            'balance outstanding at the start of each month. If your account '
            'would be overdrawn we will draw the facility automatically and '
            'charge a 1% arrangement fee.',
      ),
    ];
    final messages = <StakeholderMessage>[];
    var title = 'Business as usual';
    var situation =
        'Demand is stable and customers are paying on schedule. Review the '
        'opening position and set this month\'s policies.';
    var tests = 'Whether you understand the starting business.';

    if (_has(conditions, round, 'demandDip')) {
      title = 'A softer month';
      situation = 'Distributors report slower sell-through. Expect demand '
          'around 20% below normal this month.';
      tests = 'Whether you adjust production to demand rather than habit.';
      evidence.add(const EvidenceDoc(
        id: 'dip',
        title: 'Distributor update',
        type: 'Email',
        body: 'Sell-through is down this month; we expect to order about 20% '
            'less than usual.',
      ));
    }
    if (_has(conditions, round, 'largeOrder')) {
      title = 'A large order on long terms';
      situation = 'Vardhan Retail, a new national chain, offers to buy 1,500 '
          'units at ₹900 each (10% below list), paying 90 days after '
          'delivery. The order must be shipped this month.';
      tests = 'Growth versus liquidity.';
      evidence.add(const EvidenceDoc(
        id: 'order',
        title: 'Purchase order from Vardhan Retail',
        type: 'Email',
        body: 'We would like 1,500 units this month at ₹900 per unit. Our '
            'standard payment terms are 90 days from delivery. We may place '
            'repeat orders if this goes well.',
      ));
      messages.add(const StakeholderMessage('Meera Pillai', 'Head of Sales',
          'This is the biggest single order we have been offered. It would '
          'put us in front of a national chain.'));
    }
    if (_has(conditions, round, 'paymentDelay')) {
      title = 'A key customer will pay late';
      situation = 'Your largest distributor has written to say that half of '
          'what it owes you this month will be paid one month late.';
      tests = 'Resilience and financing headroom.';
      final due = _groupByDue(ar)[round] ?? 0;
      evidence.add(EvidenceDoc(
        id: 'delay',
        title: 'Letter from Northline Distributors',
        type: 'Email',
        body: 'Due to our own cash-flow timing we will settle 50% of this '
            'month\'s invoices now and the remainder next month. Receivables '
            'scheduled for this month total ${formatLakh(due)}.',
      ));
      messages.add(const StakeholderMessage('Arjun Rao', 'Controller',
          'We should look at whether the facility covers us this month. I '
          'would rather plan a draw than have the bank do it for us.'));
    }
    if (_has(conditions, round, 'supplierDiscount')) {
      title = _has(conditions, round, 'paymentDelay')
          ? 'Late customer, eager supplier'
          : 'An early-payment discount';
      situation = '$situation${_has(conditions, round, 'paymentDelay') ? ' ' : ''}'
          'Your main supplier offers a 2% discount if you pay this month\'s '
          'production bill immediately instead of next month.';
      if (!_has(conditions, round, 'paymentDelay')) {
        situation = 'Your main supplier offers a 2% discount if you pay this '
            'month\'s production bill immediately instead of next month.';
      }
      tests = _has(conditions, round, 'paymentDelay')
          ? 'Savings versus cash flexibility under stress.'
          : 'Savings versus cash flexibility.';
      evidence.add(const EvidenceDoc(
        id: 'discount',
        title: 'Offer from Lakshmi Components',
        type: 'Email',
        body: 'Pay this month\'s invoice on delivery and take 2% off. '
            'Otherwise our normal terms (payment next month) apply.',
      ));
    }
    if (_has(conditions, round, 'rateRise')) {
      evidence.add(const EvidenceDoc(
        id: 'rate',
        title: 'Notice of rate revision',
        type: 'Email',
        body: 'From this month, facility interest is 2.5% per month on the '
            'opening balance.',
      ));
    }
    if (_has(conditions, round, 'stabilize')) {
      title = _has(conditions, round, 'rateRise')
          ? 'Stabilise as borrowing costs rise'
          : 'Stabilise the business';
      situation = 'This is the final month. Leave the business in a position '
          'you can defend, then justify next quarter\'s policy in your memo.'
          '${_has(conditions, round, 'rateRise') ? ' The bank has raised the facility rate.' : ''}';
      tests = 'Integrated decision-making.';
    }
    return RoundBrief(
      title: title,
      situation: situation,
      tests: tests,
      evidence: evidence,
      messages: messages,
    );
  }

  Map<int, double> _groupByDue(List<Map> items) {
    final out = <int, double>{};
    for (final e in items) {
      final due = (e['due'] as num).toInt();
      out[due] = (out[due] ?? 0) + d0(e['amount']);
    }
    final keys = out.keys.toList()..sort();
    return {for (final k in keys) k: out[k]!};
  }

  @override
  RoundResult simulate(
      SimState before, Decisions d, int round, String conditions, int seed) {
    final s = cloneState(before);
    final rng = SeededRandom(seed * 31 + round * 7919);
    final noise = rng.range(-0.04, 0.04);

    final terms = strOf(d, 'creditTerms', 'net30');
    final production = numOf(d, 'production').roundToDouble();
    final borrow = numOf(d, 'borrow');
    final repay = numOf(d, 'repay');
    final acceptLarge =
        _has(conditions, round, 'largeOrder') && boolOf(d, 'acceptLargeOrder');
    final takeDiscount =
        _has(conditions, round, 'supplierDiscount') && boolOf(d, 'takeDiscount');
    final rate = _rateFor(conditions, round);

    final openingCash = d0(s['cash']);
    final openingDebt = d0(s['debt']);
    final openingAR = _sumList(s, 'ar');
    final openingInv = d0(s['invUnits']);
    var cash = openingCash;
    var debt = openingDebt;

    // 1. Financing.
    cash += borrow - repay;
    debt += borrow - repay;

    // 2. Production.
    var invUnits = d0(s['invUnits']);
    var invValue = d0(s['invValue']);
    final ap = (s['ap'] as List).cast<Map<String, dynamic>>();
    final billCost = production * unitCost;
    double supplierPaidNow = 0;
    double discountSaved = 0;
    if (takeDiscount) {
      supplierPaidNow = billCost * (1 - supplierDiscount);
      discountSaved = billCost - supplierPaidNow;
      invValue += supplierPaidNow;
      cash -= supplierPaidNow;
    } else if (production > 0) {
      invValue += billCost;
      ap.add({'due': round + 1, 'amount': billCost});
    }
    invUnits += production;

    // 3. Sales.
    var demandFactor = 1.0 + noise;
    if (_has(conditions, round, 'demandDip')) demandFactor *= 0.8;
    final demand = (baseDemand * termDemand[terms]! * demandFactor).round();
    final regularSold = math.min(demand.toDouble(), invUnits);
    var largeSold = 0.0;
    if (acceptLarge) {
      largeSold = math.min(largeOrderUnits, invUnits - regularSold);
    }
    final sold = regularSold + largeSold;
    final avgCost = invUnits > 0 ? invValue / invUnits : unitCost;
    final cogs = sold * avgCost;
    invUnits -= sold;
    invValue -= cogs;
    if (invUnits < 0.5) {
      invUnits = 0;
      invValue = 0;
    }
    final regularRevenue = regularSold * price;
    final largeRevenue = largeSold * largeOrderPrice;
    final revenue = regularRevenue + largeRevenue;
    final ar = (s['ar'] as List).cast<Map<String, dynamic>>();
    if (regularRevenue > 0) {
      ar.add({
        'due': round + termMonths[terms]!,
        'amount': regularRevenue,
        'rate': termBadDebt[terms]
      });
    }
    if (largeRevenue > 0) {
      ar.add({
        'due': round + largeOrderTermMonths,
        'amount': largeRevenue,
        'rate': largeOrderBadDebt
      });
    }
    final lostRegular = demand - regularSold;
    final lostLarge = acceptLarge ? largeOrderUnits - largeSold : 0.0;

    // 4. Collections.
    double collections = 0, writeOffs = 0, delayed = 0;
    final remainingAR = <Map<String, dynamic>>[];
    for (final item in ar) {
      final due = (item['due'] as num).toInt();
      if (due > round) {
        remainingAR.add(item);
        continue;
      }
      var amount = d0(item['amount']);
      final r = d0(item['rate']);
      if (_has(conditions, round, 'paymentDelay') && due == round) {
        final slip = amount * 0.5;
        delayed += slip;
        remainingAR.add({'due': round + 1, 'amount': slip, 'rate': r});
        amount -= slip;
      }
      collections += amount * (1 - r);
      writeOffs += amount * r;
    }
    cash += collections;

    // 5. Supplier payments.
    double supplierPayments = 0;
    final remainingAP = <Map<String, dynamic>>[];
    for (final item in ap) {
      if ((item['due'] as num).toInt() <= round) {
        supplierPayments += d0(item['amount']);
      } else {
        remainingAP.add(item);
      }
    }
    cash -= supplierPayments;

    // 6. Operating payments.
    cash -= fixedCosts;

    // 7. Interest on opening debt.
    final interest = openingDebt * rate;
    cash -= interest;

    // 8. Insufficient-cash rule.
    double autoDraw = 0, autoFee = 0, overdue = 0, lateFeeCharged = 0;
    if (cash < -0.005) {
      final headroom = math.max(0.0, facilityLimit - debt);
      autoDraw = math.min(-cash, headroom);
      if (autoDraw > 0) {
        autoFee = autoDraw * emergencyFee;
        cash += autoDraw;
        debt += autoDraw + autoFee;
      }
      if (cash < -0.005) {
        overdue = -cash;
        lateFeeCharged = overdue * lateFee;
        cash = 0;
        remainingAP.add({'due': round + 1, 'amount': overdue + lateFeeCharged});
      }
    }

    final profit = revenue -
        cogs -
        fixedCosts -
        interest -
        writeOffs -
        autoFee -
        lateFeeCharged;
    s['cash'] = cash;
    s['debt'] = debt;
    s['invUnits'] = invUnits;
    s['invValue'] = invValue;
    s['ar'] = remainingAR;
    s['ap'] = remainingAP;
    s['equity'] = d0(s['equity']) + profit;
    s['cumProfit'] = d0(s['cumProfit']) + profit;
    s['creditTerms'] = terms;
    s['lastRevenue'] = revenue;

    final closingAR = _sumList(s, 'ar');
    final metrics = <String, double>{
      'cash': cash,
      'profit': profit,
      'receivables': closingAR,
      'inventoryUnits': invUnits,
      'debt': debt,
      'headroom': facilityLimit - debt,
      'payables': _sumList(s, 'ap'),
      'revenue': revenue,
      'unitsSold': sold,
      'lostSales': lostRegular + lostLarge,
      'serviceLevel': (demand + (acceptLarge ? largeOrderUnits : 0)) == 0
          ? 1
          : sold / (demand + (acceptLarge ? largeOrderUnits : 0)),
      'cumulativeProfit': d0(s['cumProfit']),
      'dso': revenue > 0 ? closingAR / revenue * 30 : 0,
      // Supporting figures used by feedback and the faculty dashboard.
      'demand': demand.toDouble(),
      'collections': collections,
      'writeOffs': writeOffs,
      'autoDraw': autoDraw,
      'overdue': overdue,
      'interest': interest,
      'discountSaved': discountSaved,
      'largeSold': largeSold,
      'cogs': cogs,
      'equity': d0(s['equity']),
      'inventoryValue': invValue,
    };

    final ledger = <LedgerLine>[
      LedgerLine('Opening cash', openingCash, isTotal: true),
      LedgerLine('Customer collections', collections),
      LedgerLine('New borrowing (incl. automatic draw)', borrow + autoDraw),
      LedgerLine('Supplier payments', -(supplierPayments + supplierPaidNow)),
      LedgerLine('Operating payments', -fixedCosts),
      LedgerLine('Interest', -interest),
      LedgerLine('Debt repayment', -repay),
      if (overdue > 0) LedgerLine('Payments deferred (overdue)', overdue),
      LedgerLine('Closing cash', cash, isTotal: true),
    ];

    // Outcome feedback: what changed.
    final outcome = <FeedbackItem>[
      FeedbackItem('Cash moved from ${formatLakh(openingCash)} to '
          '${formatLakh(cash)} while the month\'s profit was '
          '${formatLakh(profit)}.'),
      FeedbackItem('Receivables went from ${formatLakh(openingAR)} to '
          '${formatLakh(closingAR)}; ${formatLakh(collections)} was collected.'),
      FeedbackItem('Inventory went from ${formatInt(openingInv)} to '
          '${formatInt(invUnits)} units; ${formatInt(sold)} units were sold '
          'against demand of ${formatInt(demand + (acceptLarge ? largeOrderUnits : 0))}.'),
    ];
    if (delayed > 0) {
      outcome.add(FeedbackItem(
          '${formatLakh(delayed)} of collections slipped to next month because '
          'of the customer delay.'));
    }
    if (autoDraw > 0) {
      outcome.add(FeedbackItem('The bank automatically drew '
          '${formatLakh(autoDraw)} to cover a shortfall and charged '
          '${formatLakh(autoFee)} in fees.'));
    }
    if (overdue > 0) {
      outcome.add(FeedbackItem('${formatLakh(overdue)} of payments could not '
          'be made and are now overdue, with a ${formatLakh(lateFeeCharged)} '
          'late fee.'));
    }
    if (lostRegular + lostLarge > 0) {
      outcome.add(FeedbackItem('${formatInt(lostRegular + lostLarge)} units of '
          'demand could not be filled from stock.'));
    }

    // Concept feedback: connect the change to theory.
    final concept = <FeedbackItem>[];
    if (profit > 0 && cash < openingCash) {
      concept.add(const FeedbackItem(
          'The business was profitable but cash fell: profit is recognised '
          'when goods are sold, cash arrives when customers pay.',
          conceptId: 'profit-vs-cash'));
    }
    if (closingAR > openingAR * 1.1) {
      concept.add(const FeedbackItem(
          'Sales growth on credit increased the amount of cash tied up in '
          'working capital (receivables).',
          conceptId: 'receivables-cash-conversion'));
    }
    if (invUnits > openingInv * 1.1 && invUnits > 1000) {
      concept.add(const FeedbackItem(
          'Producing ahead of sales converts cash into inventory: the cost is '
          'paid before the revenue is collected.',
          conceptId: 'inventory-investment'));
    }
    if (terms != 'net30') {
      concept.add(FeedbackItem(
          'Offering ${termLabel[terms]} terms raised modeled demand but '
          'lengthened the cash conversion cycle and increased expected bad '
          'debts to ${formatPercent(termBadDebt[terms]!, decimals: 0)}.',
          conceptId: 'receivables-cash-conversion'));
    }
    if (autoDraw > 0 || overdue > 0) {
      concept.add(const FeedbackItem(
          'Liquidity headroom is the buffer between your cash needs and the '
          'financing you can access. Planned borrowing is cheaper than an '
          'emergency draw.',
          conceptId: 'liquidity-financing'));
    }
    if (_has(conditions, round, 'supplierDiscount')) {
      final annual = math.pow(1 / (1 - supplierDiscount), 12) - 1;
      concept.add(FeedbackItem(
          'Paying one month early for a 2% discount is equivalent to earning '
          'about ${formatPercent(annual, decimals: 0)} a year on that cash, '
          'compared with a facility rate of about '
          '${formatPercent((math.pow(1 + rate, 12) - 1).toDouble(), decimals: 0)} '
          'a year — attractive only if you can spare the cash.',
          conceptId: 'cost-of-trade-credit'));
    }
    if (acceptLarge) {
      concept.add(const FeedbackItem(
          'The large order adds profit now but its cash arrives in three '
          'months, while the production cost is due next month: growth '
          'consumes liquidity before it generates it.',
          conceptId: 'growth-liquidity'));
    }
    if (concept.isEmpty) {
      concept.add(const FeedbackItem(
          'Cash and profit moved together this month because collections, '
          'production and payments were roughly in balance.',
          conceptId: 'profit-vs-cash'));
    }

    final messages = <StakeholderMessage>[];
    if (overdue > 0) {
      messages.add(const StakeholderMessage('Lakshmi Components', 'Supplier',
          'We have not received full payment for invoices due this month. '
          'Please settle the overdue balance promptly; we will add a late fee.'));
    }
    if (autoDraw > 0) {
      messages.add(const StakeholderMessage('Federal Commerce Bank',
          'Relationship manager',
          'Your account would have been overdrawn, so we drew on your facility '
          'automatically. We would prefer to see this planned in advance.'));
    }
    if (lostRegular > 100) {
      messages.add(const StakeholderMessage('Meera Pillai', 'Head of Sales',
          'We ran out of stock and had to turn distributors away. Some of them '
          'may go to competitors next month.'));
    }
    if (terms != 'net30' && cash < openingCash) {
      messages.add(const StakeholderMessage('Arjun Rao', 'Controller',
          'Sales are up, but the longer terms mean we will not see that cash '
          'for a while.'));
    }

    final warnings = <String>[];
    if (debt > facilityLimit + 0.5 && autoDraw == 0) {
      warnings.add('Debt exceeds the facility limit after fees.');
    }

    return RoundResult(
      state: s,
      metrics: metrics,
      ledger: ledger,
      outcome: outcome,
      concept: concept,
      messages: messages,
      warnings: warnings,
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
    final actual = result.metrics['cash']!;
    final terms = strOf(decisions, 'creditTerms', 'net30');
    if (predicted != null) {
      final gap = predicted - actual;
      if (gap > 200000 && terms != 'net30') {
        out.add(const FeedbackItem(
            'Your forecast expected more cash than arrived. It may have '
            'assumed collections would rise immediately, despite longer '
            'credit terms delaying them.',
            conceptId: 'receivables-cash-conversion'));
      } else if (gap > 200000 && (result.metrics['autoDraw'] ?? 0) > 0) {
        out.add(const FeedbackItem(
            'You expected more cash than the business had. Check whether your '
            'forecast included supplier payments falling due this month.',
            conceptId: 'liquidity-financing'));
      } else if (gap > 200000) {
        out.add(const FeedbackItem(
            'Your cash forecast was optimistic. Compare your assumptions '
            'with the payables and receivables schedules in the evidence '
            'room.'));
      } else if (gap < -200000) {
        out.add(const FeedbackItem(
            'Cash came in above your forecast. Which inflow did you '
            'underestimate — collections, or borrowing?'));
      }
    }
    final lower = assumptions.toLowerCase();
    if (lower.contains('profit') && lower.contains('cash') == false) {
      out.add(const FeedbackItem(
          'Your assumptions mention profit but not cash timing. In this '
          'scenario the timing of collections and payments often matters '
          'more than the month\'s profit.',
          conceptId: 'profit-vs-cash'));
    }
    return out;
  }
}
