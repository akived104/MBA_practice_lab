import 'dart:math' as math;

import '../core/format.dart';
import '../core/seeded_random.dart';
import 'engine.dart';

/// "Run the Company" — an ERP-style, cross-functional simulation.
///
/// The student runs Saffron Trail Foods, a fictional maker of granola bars,
/// through six months using screens modelled on an ERP system: sales (SD),
/// materials (MM), production (PP) and finance (FI). Every decision posts
/// through to the financial statements, so a purchasing or production
/// choice shows up in cash, inventory and profit.
///
/// Model (explicit teaching assumptions, shown to students):
///  * Two products sold in cases: Classic and Protein.
///  * Bill of materials per case — Classic: 1.2 kg oats, 0.4 kg nut & honey
///    mix, 1 packaging kit. Protein: 0.8 kg oats, 0.6 kg protein blend,
///    1 packaging kit.
///  * Purchase orders arrive at the start of the next month and are paid a
///    month after receipt. Expedited purchases arrive at once, cost 25% more
///    and are paid immediately.
///  * Production is limited by plant capacity and by the materials on hand.
///    If any material is short, the whole plan is scaled down.
///  * Demand = base × trend × event × (price ÷ competitor price)^−elasticity
///    × marketing lift × (1 ± 5% seeded noise). Unmet demand is lost.
///  * 60% of revenue is collected in the month of sale, 40% the next month.
///  * Inventory is valued at weighted average cost; conversion cost is
///    absorbed into finished goods.
class ErpEngine extends ScenarioEngine {
  static const id = 'run-the-company';

  static const double capacity = 6000;
  static const double conversionCost = 100;
  static const double overhead = 1000000;
  static const double creditLimit = 4000000;
  static const double interestRate = 0.01;
  static const double expediteMarkup = 0.25;
  static const double fgHolding = 0.02;
  static const double rmHolding = 0.01;

  static const products = ['classic', 'protein'];
  static const productNames = {'classic': 'Classic', 'protein': 'Protein'};
  static const materials = ['oats', 'nut', 'protein', 'pack'];
  static const materialNames = {
    'oats': 'Oats (kg)',
    'nut': 'Nut & honey mix (kg)',
    'protein': 'Protein blend (kg)',
    'pack': 'Packaging kits',
  };
  static const bom = {
    'classic': {'oats': 1.2, 'nut': 0.4, 'protein': 0.0, 'pack': 1.0},
    'protein': {'oats': 0.8, 'nut': 0.0, 'protein': 0.6, 'pack': 1.0},
  };
  static const basePrice = {'oats': 80.0, 'nut': 400.0, 'protein': 900.0,
    'pack': 60.0};

  static const baseDemand = {'classic': 3000.0, 'protein': 1400.0};
  static const elasticity = {'classic': 2.0, 'protein': 1.5};
  static const mktResponse = {'classic': 0.10, 'protein': 0.15};
  static const bulkUnits = 1500.0;
  static const bulkPrice = 680.0;
  static const bulkPenalty = 150.0;

  @override
  String get scenarioId => id;
  @override
  String get version => '1.0.0';
  @override
  int get roundCount => 6;
  @override
  String get roundUnit => 'Month';
  @override
  String get ledgerTitle => 'Cash reconciliation';
  @override
  String get predictionMetric => 'profit';

  @override
  List<MetricDef> get metrics => const [
        MetricDef('profit', 'Monthly profit', MetricFormat.lakh,
            headline: true),
        MetricDef('cash', 'Cash', MetricFormat.lakh, headline: true),
        MetricDef('serviceLevel', 'Service level', MetricFormat.percent,
            headline: true,
            description: 'Share of customer demand you delivered.'),
        MetricDef('inventoryValue', 'Inventory value', MetricFormat.lakh,
            headline: true,
            higherIsBetter: false,
            description: 'Raw materials and finished goods at cost.'),
        MetricDef('cumulativeProfit', 'Cumulative profit', MetricFormat.lakh,
            headline: true),
        MetricDef('revenue', 'Revenue', MetricFormat.lakh),
        MetricDef('grossMargin', 'Gross margin', MetricFormat.percent),
        MetricDef('unitsSold', 'Cases sold', MetricFormat.units),
        MetricDef('lostSales', 'Lost sales', MetricFormat.units,
            higherIsBetter: false),
        MetricDef('utilisation', 'Plant utilisation', MetricFormat.percent),
        MetricDef('loan', 'Credit line used', MetricFormat.lakh,
            higherIsBetter: false),
        MetricDef('receivables', 'Receivables', MetricFormat.lakh,
            higherIsBetter: false),
      ];

  @override
  List<String> get assumptions => [
        'Plant capacity ${formatInt(capacity)} cases a month across both '
            'products; conversion cost ₹100 a case.',
        'Bill of materials per case — Classic: 1.2 kg oats, 0.4 kg nut & '
            'honey mix, 1 packaging kit. Protein: 0.8 kg oats, 0.6 kg '
            'protein blend, 1 packaging kit.',
        'Standard purchase orders arrive at the start of next month and are '
            'paid one month after receipt. Expediting buys any shortfall '
            'immediately at +25%, paid in cash.',
        'If any material is short, the whole production plan is scaled down '
            'in proportion (the weakest material sets output).',
        'Demand responds to your price relative to the competitor '
            '(elasticity 2.0 for Classic, 1.5 for Protein) and to marketing '
            'with diminishing returns. Demand varies by ±5% (seeded).',
        'Unmet demand is lost. 60% of revenue is collected in the month of '
            'sale and 40% the next month.',
        'Fixed overhead ${formatLakh(overhead)} a month. Holding cost: 2% of '
            'finished-goods value and 1% of raw-material value a month.',
        'Credit line up to ${formatLakh(creditLimit)} at 1% a month; if cash '
            'would go negative the line is drawn automatically.',
        'Inventory is valued at weighted average cost. These are teaching '
            'assumptions, not industry estimates.',
      ];

  @override
  List<String> get orderOfEvents => const [
        'Last month\'s purchase orders are received into stock (MM)',
        'Your borrowing or repayment is posted (FI)',
        'Production runs: capacity and materials checked, shortfalls '
            'expedited if you allowed it (PP)',
        'Customer demand arrives and is filled from finished goods (SD)',
        'Cash is collected, suppliers paid and costs posted (FI)',
        'New purchase orders are placed for next month (MM)',
        'Statements are closed and the month-end reports are produced',
      ];

  @override
  List<String> get debriefQuestions => const [
        'Where did a decision in one module (sales, purchasing, production '
            'or finance) cause a problem in another?',
        'Which month did you lose the most sales or carry the most excess '
            'stock, and what in the reports could have warned you?',
        'How did your purchasing plan connect to your production plan and '
            'your sales forecast?',
        'Did you accept the bulk order? What did it do to service for your '
            'regular customers and to cash?',
      ];

  @override
  String get memoPrompt =>
      'Write a short sales and operations planning (S&OP) memo (about 300 '
      'words) for next quarter: your demand plan, production and purchasing '
      'policy, and the cash it needs. Cite the reports you relied on.';

  @override
  TransferQuestion get transfer => const TransferQuestion(
        situation:
            'A bakery plans to make 2,000 cakes next week. Each cake needs '
            '0.5 kg flour and 2 eggs. It has 600 kg of flour and 3,000 eggs '
            'in stock; deliveries take two weeks.',
        question: 'How many cakes can it actually make next week?',
        options: [
          '2,000 — the plan is what matters.',
          '1,500 — eggs limit output.',
          '1,200 — flour limits output.',
          '1,000 — both materials are short.',
        ],
        correctIndex: 2,
        explanation: 'Flour supports 600 ÷ 0.5 = 1,200 cakes; eggs support '
            '3,000 ÷ 2 = 1,500. Output is set by the scarcer material, so '
            'flour binds at 1,200 cakes. Because deliveries take two weeks, '
            'the shortfall had to be ordered two weeks ago.',
        prompt: 'Explain which material binds and what the bakery should '
            'have done two weeks ago.',
      );

  // ----------------------------------------------------------- conditions

  Map<int, String> _events(String c) => c == 'alternative'
      ? {
          1: 'normal',
          2: 'proteinCost',
          3: 'retailPromo',
          4: 'bulkOrder',
          5: 'competitorProtein',
          6: 'festival',
        }
      : {
          1: 'normal',
          2: 'retailPromo',
          3: 'proteinCost',
          4: 'competitorProtein',
          5: 'bulkOrder',
          6: 'festival',
        };

  String _event(String c, int round) => _events(c)[round] ?? 'normal';

  int _roundOf(String c, String event) =>
      _events(c).entries.firstWhere((e) => e.value == event).key;

  double _materialPrice(String c, String m, int round) {
    if (m == 'protein' && round >= _roundOf(c, 'proteinCost')) {
      return basePrice[m]! * 1.3;
    }
    return basePrice[m]!;
  }

  double _competitorPrice(String c, String p, int round) {
    if (p == 'protein') {
      return round >= _roundOf(c, 'competitorProtein') ? 1400 : 1500;
    }
    return 800;
  }

  double _eventFactor(String c, String p, int round) {
    final e = _event(c, round);
    var f = 1.0;
    if (e == 'retailPromo' && p == 'classic') f *= 1.25;
    if (e == 'festival') f *= 1.15;
    if (p == 'protein' && round >= _roundOf(c, 'competitorProtein')) {
      f *= 0.85;
    }
    return f;
  }

  double _trend(String p, int round) =>
      p == 'protein' ? math.pow(1.06, round - 1).toDouble() : 1.0;

  /// Expected demand at a given price and marketing (no noise).
  double expectedDemand(
      String c, String p, int round, double price, double marketing) {
    final comp = _competitorPrice(c, p, round);
    return baseDemand[p]! *
        _trend(p, round) *
        _eventFactor(c, p, round) *
        math.pow(price / comp, -elasticity[p]!) *
        (1 + mktResponse[p]! * math.log(1 + marketing / lakh));
  }

  // ---------------------------------------------------------------- state

  @override
  SimState initialState(String conditions, int seed) {
    final rm = {'oats': 4000.0, 'nut': 1200.0, 'protein': 900.0,
      'pack': 5000.0};
    final rmValue = {for (final m in materials) m: rm[m]! * basePrice[m]!};
    final fg = {'classic': 800.0, 'protein': 400.0};
    final fgCost = {'classic': 416.0, 'protein': 764.0};
    final fgValue = {for (final p in products) p: fg[p]! * fgCost[p]!};
    final onOrder = {
      'oats': {'qty': 3000.0, 'cost': 80.0},
      'nut': {'qty': 1000.0, 'cost': 400.0},
      'protein': {'qty': 800.0, 'cost': 900.0},
      'pack': {'qty': 4000.0, 'cost': 60.0},
    };
    const cash = 2500000.0, ar = 1200000.0, ap = 600000.0;
    final inv = rmValue.values.fold<double>(0, (a, b) => a + b) +
        fgValue.values.fold<double>(0, (a, b) => a + b);
    return {
      'cash': cash,
      'ar': ar,
      'ap': ap,
      'loan': 0.0,
      'rm': rm,
      'rmValue': rmValue,
      'fg': fg,
      'fgValue': fgValue,
      'onOrder': onOrder,
      'equity': cash + ar + inv - ap,
      'cumProfit': 0.0,
      'lastPrice': {'classic': 800.0, 'protein': 1500.0},
      'lastSales': {'classic': 3000.0, 'protein': 1400.0},
      'lastDemand': {'classic': 3000.0, 'protein': 1400.0},
      'lastProduction': {'classic': 3000.0, 'protein': 1400.0},
      'lastRevenue': 4500000.0,
      'lastProfit': 0.0,
      'pnl': <String, dynamic>{},
    };
  }

  static Map<String, double> _map(dynamic m) =>
      (m as Map).map((k, v) => MapEntry(k as String, (v as num).toDouble()));

  double _inventoryValue(SimState s) =>
      _map(s['rmValue']).values.fold<double>(0, (a, b) => a + b) +
      _map(s['fgValue']).values.fold<double>(0, (a, b) => a + b);

  @override
  Map<String, double> openingMetrics(SimState s) => {
        'profit': 0,
        'cash': d0(s['cash']),
        'serviceLevel': 1,
        'inventoryValue': _inventoryValue(s),
        'cumulativeProfit': 0,
        'revenue': d0(s['lastRevenue']),
        'grossMargin': 0.4,
        'unitsSold': 4400,
        'lostSales': 0,
        'utilisation': 4400 / capacity,
        'loan': 0,
        'receivables': d0(s['ar']),
      };

  // ------------------------------------------------------------ decisions

  @override
  List<DecisionSpec> decisionSpecs(SimState s, int round, String conditions) {
    final lastPrice = _map(s['lastPrice']);
    final lastProd = _map(s['lastProduction']);
    final loan = d0(s['loan']);
    return [
      DecisionSpec(
        id: 'priceClassic',
        group: 'SD · Sales',
        label: 'Classic: price per case',
        help: 'Competitor Classic price: ${formatRupees(_competitorPrice(conditions, 'classic', round))}.',
        kind: DecisionKind.slider,
        min: 600,
        max: 1000,
        step: 10,
        format: MetricFormat.rupees,
        defaultValue: lastPrice['classic']!,
        concept: 'price-elasticity',
      ),
      DecisionSpec(
        id: 'priceProtein',
        group: 'SD · Sales',
        label: 'Protein: price per case',
        help: 'Competitor Protein price: ${formatRupees(_competitorPrice(conditions, 'protein', round))}.',
        kind: DecisionKind.slider,
        min: 1100,
        max: 1900,
        step: 10,
        format: MetricFormat.rupees,
        defaultValue: lastPrice['protein']!,
        concept: 'price-elasticity',
      ),
      const DecisionSpec(
        id: 'mktClassic',
        group: 'SD · Sales',
        label: 'Classic: marketing spend',
        help: 'Trade promotion and digital ads. Returns diminish.',
        kind: DecisionKind.slider,
        min: 0,
        max: 500000,
        step: 25000,
        format: MetricFormat.lakh,
        defaultValue: 100000.0,
        concept: 'sop-planning',
      ),
      const DecisionSpec(
        id: 'mktProtein',
        group: 'SD · Sales',
        label: 'Protein: marketing spend',
        help: 'Protein buyers respond more strongly to marketing.',
        kind: DecisionKind.slider,
        min: 0,
        max: 500000,
        step: 25000,
        format: MetricFormat.lakh,
        defaultValue: 100000.0,
        concept: 'sop-planning',
      ),
      if (_event(conditions, round) == 'bulkOrder')
        const DecisionSpec(
          id: 'acceptBulk',
          group: 'SD · Sales',
          label: 'Accept the FreshMart bulk order?',
          help: '1,500 Classic cases at ₹680, paid in full next month. '
              'Filled before regular customers; ₹150 penalty per case short.',
          kind: DecisionKind.toggle,
          defaultValue: false,
          concept: 'sop-planning',
        ),
      DecisionSpec(
        id: 'prodClassic',
        group: 'PP · Production',
        label: 'Classic: production plan',
        help: 'Cases to make this month. Plant capacity '
            '${formatInt(capacity)} cases in total.',
        kind: DecisionKind.slider,
        min: 0,
        max: capacity,
        step: 100,
        format: MetricFormat.units,
        defaultValue: lastProd['classic']!,
        concept: 'mrp-bom',
      ),
      DecisionSpec(
        id: 'prodProtein',
        group: 'PP · Production',
        label: 'Protein: production plan',
        help: 'Cases to make this month.',
        kind: DecisionKind.slider,
        min: 0,
        max: capacity,
        step: 100,
        format: MetricFormat.units,
        defaultValue: lastProd['protein']!,
        concept: 'mrp-bom',
      ),
      const DecisionSpec(
        id: 'expedite',
        group: 'PP · Production',
        label: 'Expedite material shortfalls',
        help: 'If materials on hand cannot cover the plan, buy the gap now '
            'at +25%, paid in cash. Otherwise production is scaled down.',
        kind: DecisionKind.toggle,
        defaultValue: false,
        concept: 'mrp-bom',
      ),
      for (final m in materials)
        DecisionSpec(
          id: 'order_$m',
          group: 'MM · Purchasing',
          label: 'Purchase order: ${materialNames[m]}',
          help: 'Arrives next month at '
              '${formatRupees(_materialPrice(conditions, m, round))} per '
              '${m == 'pack' ? 'kit' : 'kg'}; paid a month after receipt.',
          kind: DecisionKind.slider,
          min: 0,
          max: switch (m) {
            'oats' => 20000,
            'nut' => 6000,
            'protein' => 6000,
            _ => 15000,
          },
          step: m == 'oats' || m == 'pack' ? 250 : 100,
          format: MetricFormat.number,
          unit: m == 'pack' ? ' kits' : ' kg',
          defaultValue: switch (m) {
            'oats' => 4500.0,
            'nut' => 1200.0,
            'protein' => 900.0,
            _ => 4500.0,
          },
          concept: 'mrp-bom',
        ),
      DecisionSpec(
        id: 'financing',
        group: 'FI · Finance',
        label: 'Draw (+) or repay (−) the credit line',
        help: 'Currently drawn: ${formatLakh(loan)} of '
            '${formatLakh(creditLimit)}. Unplanned shortfalls are drawn '
            'automatically.',
        kind: DecisionKind.slider,
        min: -creditLimit,
        max: creditLimit,
        step: 100000,
        format: MetricFormat.lakh,
        defaultValue: 0.0,
        concept: 'integrated-financials',
      ),
    ];
  }

  /// Materials needed for a production plan.
  Map<String, double> requirements(double classic, double protein) => {
        for (final m in materials)
          m: classic * bom['classic']![m]! + protein * bom['protein']![m]!
      };

  Map<String, double> _available(SimState s) {
    final rm = _map(s['rm']);
    final on = (s['onOrder'] as Map);
    return {
      for (final m in materials)
        m: rm[m]! + d0((on[m] as Map)['qty'])
    };
  }

  @override
  List<ValidationIssue> validate(
      SimState s, Decisions d, int round, String conditions) {
    final out = <ValidationIssue>[];
    final pc = numOf(d, 'prodClassic'), pp = numOf(d, 'prodProtein');
    if (pc < 0 || pp < 0) {
      out.add(const ValidationIssue(
          Severity.error, 'Production cannot be negative.'));
    }
    if (pc + pp > capacity) {
      out.add(ValidationIssue(
          Severity.error,
          'The production plan (${formatInt(pc + pp)} cases) exceeds plant '
          'capacity of ${formatInt(capacity)} cases.',
          field: 'prodProtein'));
    }
    final fin = numOf(d, 'financing');
    final loan = d0(s['loan']);
    if (fin < 0 && -fin > loan + 0.5) {
      out.add(ValidationIssue(Severity.error,
          'You can repay at most the ${formatLakh(loan)} currently drawn.',
          field: 'financing'));
    }
    if (fin > 0 && loan + fin > creditLimit + 0.5) {
      out.add(ValidationIssue(Severity.error,
          'The credit line limit is ${formatLakh(creditLimit)}.',
          field: 'financing'));
    }
    final need = requirements(pc, pp);
    final have = _available(s);
    final short = [
      for (final m in materials)
        if (need[m]! > have[m]! + 1e-6) m
    ];
    if (short.isNotEmpty) {
      final names = short.map((m) => materialNames[m]!).join(', ');
      out.add(ValidationIssue(
          Severity.warning,
          boolOf(d, 'expedite')
              ? 'MRP: stock is short of $names for this plan. The gap will be '
                  'expedited at +25%.'
              : 'MRP: stock is short of $names for this plan. Production '
                  'will be scaled down unless you expedite.'));
    }
    for (final p in products) {
      final price = numOf(d, p == 'classic' ? 'priceClassic' : 'priceProtein');
      final cost = _stdCost(conditions, p, round);
      if (price > 0 && price < cost) {
        out.add(ValidationIssue(
            Severity.warning,
            '${productNames[p]} price is below its standard cost '
            '(${formatRupees(cost)}).'));
      }
    }
    return out;
  }

  double _stdCost(String c, String p, int round) =>
      materials.fold<double>(
          0, (a, m) => a + bom[p]![m]! * _materialPrice(c, m, round)) +
      conversionCost;

  // ---------------------------------------------------------------- brief

  @override
  RoundBrief roundBrief(SimState s, int round, String conditions) {
    final rm = _map(s['rm']);
    final rmValue = _map(s['rmValue']);
    final fg = _map(s['fg']);
    final fgValue = _map(s['fgValue']);
    final on = s['onOrder'] as Map;
    final lastPrice = _map(s['lastPrice']);
    final lastSales = _map(s['lastSales']);
    final lastDemand = _map(s['lastDemand']);
    final lastProd = _map(s['lastProduction']);
    final pnl = (s['pnl'] as Map? ?? const {});
    final event = _event(conditions, round);

    String fc(String p) {
      final mid = expectedDemand(conditions, p, round, lastPrice[p]!, 100000);
      return '${formatInt((mid * 0.9 / 10).round() * 10)}–'
          '${formatInt((mid * 1.1 / 10).round() * 10)}';
    }

    final evidence = <EvidenceDoc>[
      EvidenceDoc(
        id: 'sd01',
        code: 'SD-01',
        title: 'Sales analysis — last month',
        type: 'ERP report',
        body: 'Orders, deliveries and lost sales by product.',
        table: [
          ['Product', 'Price', 'Demand', 'Delivered', 'Lost'],
          for (final p in products)
            [
              productNames[p]!,
              formatRupees(lastPrice[p]!),
              formatInt(lastDemand[p]!),
              formatInt(lastSales[p]!),
              formatInt(math.max(0, lastDemand[p]! - lastSales[p]!)),
            ],
        ],
      ),
      EvidenceDoc(
        id: 'sd02',
        code: 'SD-02',
        title: 'Demand forecast — this month',
        type: 'ERP report',
        body: 'Sales team forecast at last month\'s prices and ₹1.0 L '
            'marketing per product. Ranges reflect normal variation.',
        table: [
          ['Product', 'Forecast (cases)', 'Competitor price'],
          for (final p in products)
            [
              productNames[p]!,
              fc(p),
              formatRupees(_competitorPrice(conditions, p, round)),
            ],
          if (event == 'bulkOrder')
            ['FreshMart bulk order', '1,500 (if accepted)', '₹680 offered'],
        ],
      ),
      EvidenceDoc(
        id: 'mm01',
        code: 'MM-01',
        title: 'Stock overview',
        type: 'ERP report',
        body: 'Raw materials on hand and purchase orders arriving at the '
            'start of this month.',
        table: [
          ['Material', 'On hand', 'Arriving', 'Available', 'Avg cost'],
          for (final m in materials)
            [
              materialNames[m]!,
              formatInt(rm[m]!),
              formatInt(d0((on[m] as Map)['qty'])),
              formatInt(rm[m]! + d0((on[m] as Map)['qty'])),
              formatRupees(rm[m]! > 0 ? rmValue[m]! / rm[m]! : basePrice[m]!),
            ],
        ],
      ),
      EvidenceDoc(
        id: 'mm02',
        code: 'MM-02',
        title: 'Bill of materials and purchase prices',
        type: 'ERP report',
        body: 'Material needed per case and this month\'s purchase price.',
        table: [
          ['Material', 'Classic / case', 'Protein / case', 'Price'],
          for (final m in materials)
            [
              materialNames[m]!,
              bom['classic']![m]!.toStringAsFixed(1),
              bom['protein']![m]!.toStringAsFixed(1),
              formatRupees(_materialPrice(conditions, m, round)),
            ],
          [
            'Standard cost / case',
            formatRupees(_stdCost(conditions, 'classic', round)),
            formatRupees(_stdCost(conditions, 'protein', round)),
            '',
          ],
        ],
      ),
      EvidenceDoc(
        id: 'pp01',
        code: 'PP-01',
        title: 'Production and finished goods',
        type: 'ERP report',
        body: 'Plant capacity ${formatInt(capacity)} cases a month.',
        table: [
          ['Product', 'Made last month', 'Finished stock', 'Stock value'],
          for (final p in products)
            [
              productNames[p]!,
              formatInt(lastProd[p]!),
              formatInt(fg[p]!),
              formatLakh(fgValue[p]!),
            ],
        ],
      ),
      EvidenceDoc(
        id: 'fi01',
        code: 'FI-01',
        title: 'Balance sheet',
        type: 'ERP report',
        body: 'Position at the start of the month.',
        table: [
          ['Item', 'Amount'],
          ['Cash', formatLakh(d0(s['cash']))],
          ['Receivables', formatLakh(d0(s['ar']))],
          [
            'Raw materials',
            formatLakh(rmValue.values.fold<double>(0, (a, b) => a + b))
          ],
          [
            'Finished goods',
            formatLakh(fgValue.values.fold<double>(0, (a, b) => a + b))
          ],
          ['Payables', formatLakh(d0(s['ap']))],
          ['Credit line', formatLakh(d0(s['loan']))],
          ['Equity', formatLakh(d0(s['equity']))],
        ],
      ),
      if (pnl.isNotEmpty)
        EvidenceDoc(
          id: 'fi02',
          code: 'FI-02',
          title: 'Profit and loss — last month',
          type: 'ERP report',
          body: 'Accrual view of last month.',
          table: [
            ['Line', 'Amount'],
            for (final e in pnl.entries)
              [e.key as String, formatLakh(e.value as num)],
          ],
        ),
      EvidenceDoc(
        id: 'fi03',
        code: 'FI-03',
        title: 'Cash commitments this month',
        type: 'ERP report',
        body: 'Known payments and receipts before your decisions.',
        table: [
          ['Item', 'Amount'],
          ['Collections due (last month\'s receivables)',
            formatLakh(d0(s['ar']))],
          ['Supplier payments due', formatLakh(-d0(s['ap']))],
          ['Fixed overhead', formatLakh(-overhead)],
          ['Interest', formatLakh(-d0(s['loan']) * interestRate)],
          ['Credit line headroom',
            formatLakh(creditLimit - d0(s['loan']))],
        ],
      ),
    ];

    final messages = <StakeholderMessage>[];
    final headlines = <String>[];
    var title = 'Your first month in charge';
    var situation = 'You run Saffron Trail Foods, which makes Classic and '
        'Protein granola bars sold to retailers in cases. Each module of the '
        'ERP system needs a decision: prices and marketing (SD), the '
        'production plan (PP), purchase orders for next month (MM) and '
        'financing (FI). Check the reports before you commit.';
    var tests = 'Whether you connect the sales forecast, the production plan '
        'and material purchases.';
    headlines.add('Packaged-snacks category grows as health-conscious '
        'buyers trade up (simulated).');

    switch (event) {
      case 'retailPromo':
        title = 'Retail promotion month';
        situation = 'Two large retail chains are featuring breakfast bars '
            'in their end-aisle displays. Classic demand is expected to run '
            'about 25% above normal this month only.';
        tests = 'Whether you raise production and check materials before a '
            'known demand spike.';
        messages.add(const StakeholderMessage('Meera Pillai', 'Head of sales',
            'The chains want guaranteed supply for the promotion. If we run '
            'out, they will give the space to a competitor next time.',
            subject: 'Promotion — please confirm Classic supply',
            urgent: true));
        headlines.add('Retailers expand breakfast-bar shelf space for the '
            'month (simulated).');
      case 'proteinCost':
        title = 'Protein blend price rise';
        situation = 'Your protein blend supplier has raised its price by 30% '
            'for all orders placed from this month. The Protein bar\'s '
            'standard cost rises to '
            '${formatRupees(_stdCost(conditions, 'protein', round))} a case.';
        tests = 'Cost pass-through, and whether you look at margin by '
            'product.';
        messages.add(const StakeholderMessage('Arjun Rao', 'Procurement',
            'Whey prices are up worldwide. I can\'t get the old price. Do we '
            'pass it on, or protect volume?',
            subject: 'Protein blend: new price list'));
        headlines.add('Dairy protein prices climb on strong global demand '
            '(simulated).');
      case 'competitorProtein':
        title = 'A competitor launches a protein bar';
        situation = 'FitCrunch has launched a protein bar at ₹1,400 a case '
            'with heavy promotion. Sales expect Protein demand to fall '
            'about 15% at your current price, and the competitor is staying.';
        tests = 'Responding to competition with margin and inventory in mind.';
        messages.add(const StakeholderMessage('Meera Pillai', 'Head of sales',
            'FitCrunch is everywhere. I think we need to match on price or '
            'outspend them on marketing.',
            subject: 'FitCrunch launch'));
        messages.add(const StakeholderMessage('Kiran Desai', 'Plant manager',
            'If Protein slows down, tell me early. I have a lot of protein '
            'blend coming in.',
            subject: 'Production plan for Protein'));
        headlines.add('New entrant FitCrunch targets gym-goers with '
            'low-priced protein bars (simulated).');
      case 'bulkOrder':
        title = 'A bulk order from FreshMart';
        situation = 'FreshMart, a wholesale club, offers to buy 1,500 Classic '
            'cases at ₹680 this month, paid in full next month. The order '
            'is filled before regular customers, and each case you fail to '
            'deliver costs a ₹150 penalty.';
        tests = 'Evaluating an order on contribution, capacity, materials '
            'and cash timing together.';
        messages.add(const StakeholderMessage('Meera Pillai', 'Head of sales',
            'This is our biggest single order ever. We should take it.',
            subject: 'FreshMart — decision needed this month',
            urgent: true));
        messages.add(const StakeholderMessage('Nisha Kapoor', 'CFO',
            'Check what it does to cash: we pay for materials and '
            'conversion now, and collect next month.',
            subject: 'Re: FreshMart'));
      case 'festival':
        title = 'Festival season';
        situation = 'Festival gifting lifts demand for both products by about '
            '15%. It is the last month of the year: the bank will review '
            'your credit line, and the board will look at profit, cash and '
            'inventory.';
        tests = 'Finishing the year with a balanced plan rather than '
            'stock-building or fire-fighting.';
        messages.add(const StakeholderMessage('Nisha Kapoor', 'CFO',
            'The bank prefers to see the credit line below ₹20 L at '
            'year-end, and the board will ask about any excess stock.',
            subject: 'Year-end review'));
        headlines.add('Festival demand lifts packaged-food sales '
            '(simulated).');
      default:
        messages.add(const StakeholderMessage('Nisha Kapoor', 'CFO',
            'Welcome aboard. Remember that what you order this month is '
            'what the plant can use next month.',
            subject: 'Welcome — how the month works'));
    }
    if (d0(s['cash']) < 800000) {
      messages.add(const StakeholderMessage('Nisha Kapoor', 'CFO',
          'Cash is getting tight. Please look at FI-03 before committing '
          'to purchases.',
          subject: 'Cash position',
          urgent: true));
    }
    return RoundBrief(
        title: title,
        situation: situation,
        tests: tests,
        evidence: evidence,
        messages: messages,
        headlines: headlines);
  }

  // -------------------------------------------------------------- simulate

  @override
  RoundResult simulate(
      SimState before, Decisions d, int round, String conditions, int seed) {
    final s = cloneState(before);
    final rng = SeededRandom(seed * 31 + round * 7919);
    final event = _event(conditions, round);

    final rm = _map(s['rm']);
    final rmValue = _map(s['rmValue']);
    final fg = _map(s['fg']);
    final fgValue = _map(s['fgValue']);
    final on = (s['onOrder'] as Map);
    final openingCash = d0(s['cash']);
    var cash = openingCash;
    final arOld = d0(s['ar']);
    final apOld = d0(s['ap']);
    var loan = d0(s['loan']);

    // 1. Receive last month's orders (posted to payables).
    var received = 0.0;
    for (final m in materials) {
      final o = on[m] as Map;
      final q = d0(o['qty']), c = d0(o['cost']);
      rm[m] = rm[m]! + q;
      rmValue[m] = rmValue[m]! + q * c;
      received += q * c;
    }

    // 2. Financing.
    final fin = numOf(d, 'financing');
    loan += fin;
    cash += fin;

    // 3. Production with MRP check.
    final planC = numOf(d, 'prodClassic'), planP = numOf(d, 'prodProtein');
    final need = requirements(planC, planP);
    final expedite = boolOf(d, 'expedite');
    var expediteCost = 0.0;
    var scale = 1.0;
    final shortMaterials = <String>[];
    for (final m in materials) {
      final gap = need[m]! - rm[m]!;
      if (gap > 1e-6) {
        shortMaterials.add(m);
        if (expedite) {
          final price = _materialPrice(conditions, m, round) *
              (1 + expediteMarkup);
          rm[m] = rm[m]! + gap;
          rmValue[m] = rmValue[m]! + gap * price;
          expediteCost += gap * price;
        } else {
          scale = math.min(scale, rm[m]! / need[m]!);
        }
      }
    }
    cash -= expediteCost;
    final made = {
      'classic': (planC * scale).floorToDouble(),
      'protein': (planP * scale).floorToDouble(),
    };
    var conversion = 0.0;
    for (final p in products) {
      if (made[p]! <= 0) continue;
      var matCost = 0.0;
      for (final m in materials) {
        final q = made[p]! * bom[p]![m]!;
        if (q <= 0) continue;
        final avg = rmValue[m]! / rm[m]!;
        rm[m] = rm[m]! - q;
        rmValue[m] = rmValue[m]! - q * avg;
        if (rm[m]! < 1e-6) {
          rm[m] = 0;
          rmValue[m] = 0;
        }
        matCost += q * avg;
      }
      final conv = made[p]! * conversionCost;
      conversion += conv;
      fg[p] = fg[p]! + made[p]!;
      fgValue[p] = fgValue[p]! + matCost + conv;
    }
    cash -= conversion;

    // 4. Demand and deliveries.
    final price = {
      'classic': numOf(d, 'priceClassic', 800),
      'protein': numOf(d, 'priceProtein', 1500),
    };
    final mkt = {
      'classic': numOf(d, 'mktClassic'),
      'protein': numOf(d, 'mktProtein'),
    };
    final demand = <String, double>{};
    final sold = <String, double>{};
    var revenue = 0.0, cogs = 0.0;
    var bulkDelivered = 0.0, bulkShort = 0.0;
    final acceptBulk = event == 'bulkOrder' && boolOf(d, 'acceptBulk');
    final cogsBy = <String, double>{};
    for (final p in products) {
      final noise = rng.range(-0.05, 0.05);
      demand[p] = (expectedDemand(conditions, p, round, price[p]!, mkt[p]!) *
              (1 + noise))
          .roundToDouble();
      var avail = fg[p]!;
      final avgCost = avail > 0 ? fgValue[p]! / avail : 0.0;
      var out = 0.0;
      if (p == 'classic' && acceptBulk) {
        bulkDelivered = math.min(bulkUnits, avail);
        bulkShort = bulkUnits - bulkDelivered;
        avail -= bulkDelivered;
      }
      sold[p] = math.min(demand[p]!, avail);
      out = sold[p]! + (p == 'classic' ? bulkDelivered : 0);
      revenue += sold[p]! * price[p]!;
      cogsBy[p] = out * avgCost;
      cogs += cogsBy[p]!;
      fg[p] = fg[p]! - out;
      fgValue[p] = fg[p]! < 1e-6 ? 0 : fgValue[p]! - out * avgCost;
      if (fg[p]! < 1e-6) fg[p] = 0;
    }
    final bulkRevenue = bulkDelivered * bulkPrice;
    final penalty = bulkShort * bulkPenalty;

    // 5. Cash and costs.
    final collections = arOld + revenue * 0.6;
    final arNew = revenue * 0.4 + bulkRevenue;
    cash += collections;
    cash -= apOld;
    final marketing = mkt.values.fold<double>(0, (a, b) => a + b);
    final holding =
        fgValue.values.fold<double>(0, (a, b) => a + b) * fgHolding +
            rmValue.values.fold<double>(0, (a, b) => a + b) * rmHolding;
    final interest = d0(before['loan']) * interestRate;
    cash -= overhead + marketing + holding + interest + penalty;
    var autoDraw = 0.0;
    if (cash < 0) {
      autoDraw = -cash;
      loan += autoDraw;
      cash = 0;
    }

    // 6. New purchase orders.
    final newOrders = <String, dynamic>{};
    var committed = 0.0;
    for (final m in materials) {
      final q = numOf(d, 'order_$m');
      final c = _materialPrice(conditions, m, round);
      newOrders[m] = {'qty': q, 'cost': c};
      committed += q * c;
    }

    // 7. Close the month.
    final totalRevenue = revenue + bulkRevenue;
    final gross = totalRevenue - cogs;
    final profit =
        gross - marketing - overhead - holding - interest - penalty;
    final equity = d0(s['equity']) + profit;
    s['cash'] = cash;
    s['ar'] = arNew;
    s['ap'] = received;
    s['loan'] = loan;
    s['rm'] = rm;
    s['rmValue'] = rmValue;
    s['fg'] = fg;
    s['fgValue'] = fgValue;
    s['onOrder'] = newOrders;
    s['equity'] = equity;
    s['cumProfit'] = d0(s['cumProfit']) + profit;
    s['lastPrice'] = price;
    s['lastSales'] = {
      'classic': sold['classic']! + bulkDelivered,
      'protein': sold['protein']!,
    };
    s['lastDemand'] = {
      'classic': demand['classic']! + (acceptBulk ? bulkUnits : 0),
      'protein': demand['protein']!,
    };
    s['lastProduction'] = made;
    s['lastRevenue'] = totalRevenue;
    s['lastProfit'] = profit;
    s['pnl'] = {
      'Revenue': totalRevenue,
      'Cost of goods sold': -cogs,
      'Gross profit': gross,
      'Marketing': -marketing,
      'Overhead': -overhead,
      'Holding costs': -holding,
      'Interest': -interest,
      if (penalty > 0) 'Delivery penalty': -penalty,
      'Net profit': profit,
    };

    final totalDemand = demand.values.fold<double>(0, (a, b) => a + b) +
        (acceptBulk ? bulkUnits : 0);
    final totalSold = sold.values.fold<double>(0, (a, b) => a + b) +
        bulkDelivered;
    final invValue = _inventoryValue(s);
    final metrics = <String, double>{
      'profit': profit,
      'cash': cash,
      'serviceLevel': totalDemand > 0 ? totalSold / totalDemand : 1,
      'inventoryValue': invValue,
      'cumulativeProfit': d0(s['cumProfit']),
      'revenue': totalRevenue,
      'grossMargin': totalRevenue > 0 ? gross / totalRevenue : 0,
      'unitsSold': totalSold,
      'lostSales': totalDemand - totalSold,
      'utilisation': (made['classic']! + made['protein']!) / capacity,
      'loan': loan,
      'receivables': arNew,
      'expediteCost': expediteCost,
      'productionScale': scale,
      'committedOrders': committed,
    };

    final ledger = <LedgerLine>[
      LedgerLine('Opening cash', openingCash, isTotal: true),
      LedgerLine('Collections from customers', collections),
      LedgerLine('Payments to suppliers', -apOld),
      if (expediteCost > 0) LedgerLine('Expedited materials', -expediteCost),
      LedgerLine('Conversion costs', -conversion),
      LedgerLine('Marketing', -marketing),
      LedgerLine('Overhead', -overhead),
      LedgerLine('Holding costs', -holding),
      if (interest > 0) LedgerLine('Interest', -interest),
      if (penalty > 0) LedgerLine('FreshMart penalty', -penalty),
      if (fin != 0) LedgerLine(fin > 0 ? 'Credit line drawn' : 'Credit line repaid', fin),
      if (autoDraw > 0) LedgerLine('Automatic credit line draw', autoDraw),
      LedgerLine('Closing cash', cash, isTotal: true),
    ];

    final outcome = <FeedbackItem>[
      FeedbackItem('You made ${formatInt(made['classic']!)} Classic and '
          '${formatInt(made['protein']!)} Protein cases and delivered '
          '${formatInt(totalSold)} of ${formatInt(totalDemand)} cases '
          'demanded (${formatPercent(metrics['serviceLevel']!, decimals: 0)} '
          'service).'),
      FeedbackItem('Profit was ${formatLakh(profit)} on revenue of '
          '${formatLakh(totalRevenue)}; cash moved from '
          '${formatLakh(openingCash)} to ${formatLakh(cash)}.'),
      FeedbackItem('Inventory closed at ${formatLakh(invValue)} '
          '(finished goods: ${formatInt(fg['classic']!)} Classic, '
          '${formatInt(fg['protein']!)} Protein cases).'),
    ];
    if (acceptBulk) {
      outcome.add(FeedbackItem(bulkShort > 0
          ? 'FreshMart received ${formatInt(bulkDelivered)} of 1,500 cases; '
              'the shortfall cost ${formatLakh(penalty)} in penalties.'
          : 'FreshMart received the full 1,500 cases. You collect '
              '${formatLakh(bulkRevenue)} next month.'));
    }
    if (autoDraw > 0) {
      outcome.add(FeedbackItem('Cash ran short, so '
          '${formatLakh(autoDraw)} was drawn automatically on the credit '
          'line.'));
    }

    final concept = <FeedbackItem>[];
    if (scale < 1) {
      concept.add(FeedbackItem(
          'MRP shortage: ${shortMaterials.map((m) => materialNames[m]).join(', ')} '
          'could only support ${formatPercent(scale, decimals: 0)} of your '
          'plan, so output was cut. Materials must be ordered a month ahead '
          'of the production they feed.',
          conceptId: 'mrp-bom'));
    }
    if (expediteCost > 0) {
      concept.add(FeedbackItem(
          'Expediting covered a material gap but cost '
          '${formatLakh(expediteCost * expediteMarkup / (1 + expediteMarkup))} '
          'more than ordering on time.',
          conceptId: 'mrp-bom'));
    }
    final lost = totalDemand - totalSold;
    if (lost > 200) {
      concept.add(FeedbackItem(
          'You lost ${formatInt(lost)} cases of demand. Matching the '
          'production plan to the forecast (S&OP) is cheaper than lost '
          'customers.',
          conceptId: 'sop-planning'));
    }
    for (final p in products) {
      final cover = demand[p]! > 0 ? fg[p]! / demand[p]! : 0;
      if (cover > 0.8) {
        concept.add(FeedbackItem(
            '${productNames[p]} finished stock now covers about '
            '${(cover * 4.3).toStringAsFixed(1)} weeks of demand. Excess '
            'stock ties up cash and adds holding cost.',
            conceptId: 'sop-planning'));
      }
    }
    if ((profit > 0 && cash < openingCash - 300000) ||
        (profit < 0 && cash > openingCash + 300000)) {
      concept.add(FeedbackItem(
          'Profit (${formatLakh(profit)}) and cash change '
          '(${formatLakh(cash - openingCash)}) moved differently: '
          'receivables, inventory and payables sit between them.',
          conceptId: 'integrated-financials'));
    }
    if (concept.isEmpty) {
      concept.add(const FeedbackItem(
          'Every operational choice posted to the statements: sales to '
          'revenue and receivables, purchases to inventory and payables, '
          'production to finished-goods value.',
          conceptId: 'integrated-financials'));
    }

    final messages = <StakeholderMessage>[];
    if (scale < 1) {
      messages.add(const StakeholderMessage('Kiran Desai', 'Plant manager',
          'We stopped the line early: materials ran out. I need purchase '
          'orders that match the plan.',
          subject: 'Line stoppage'));
    }
    if (lost > 300) {
      messages.add(const StakeholderMessage('Meera Pillai', 'Head of sales',
          'Retailers had empty shelves for us this month. Two buyers have '
          'complained.',
          subject: 'Stock-outs'));
    }
    if (invValue > 4000000) {
      messages.add(const StakeholderMessage('Nisha Kapoor', 'CFO',
          'Inventory has climbed sharply. That is cash sitting in the '
          'warehouse.',
          subject: 'Inventory levels'));
    }
    if (round == roundCount && loan > 2000000) {
      messages.add(const StakeholderMessage('Bank relationship manager',
          'Lender',
          'The credit line is above the level we discussed for year-end. '
          'We will need a repayment plan.',
          subject: 'Annual review'));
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
    if (predicted != null) {
      final gap = predicted - actual;
      if (gap > 300000 && (result.metrics['productionScale'] ?? 1) < 1) {
        out.add(const FeedbackItem(
            'Your forecast assumed the full production plan would run. '
            'Check stock in MM-01 against the bill of materials first.',
            conceptId: 'mrp-bom'));
      } else if (gap > 300000 && result.metrics['lostSales']! > 200) {
        out.add(const FeedbackItem(
            'Your profit forecast counted sales you could not deliver.',
            conceptId: 'sop-planning'));
      } else if (gap.abs() > 300000) {
        out.add(FeedbackItem(gap > 0
            ? 'Profit fell short of your forecast. Compare the P&L lines '
                '(FI-02) with what you expected.'
            : 'Profit beat your forecast. Which line surprised you?'));
      }
    }
    final a = assumptions.toLowerCase();
    if (!a.contains('material') &&
        !a.contains('stock') &&
        !a.contains('inventory') &&
        !a.contains('mrp')) {
      out.add(const FeedbackItem(
          'Your assumptions do not mention materials or stock. In an '
          'integrated plan, what you can sell depends on what you bought '
          'last month.',
          conceptId: 'mrp-bom'));
    }
    return out;
  }
}
