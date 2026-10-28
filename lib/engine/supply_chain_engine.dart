import 'dart:math' as math;

import '../core/format.dart';
import '../core/seeded_random.dart';
import 'engine.dart';

/// "Demand Shock" — replenishment under lead times, variability and a
/// supplier disruption.
///
/// The student is the supply planner at Monsoon Shield, a fictional
/// distributor of mosquito-repellent refills. An early monsoon makes demand
/// jump, a supplier slips, and then the peak passes. Ordering decisions
/// show safety stock, pipeline inventory, dual sourcing and the bullwhip
/// effect.
class SupplyChainEngine extends ScenarioEngine {
  static const id = 'demand-shock';

  static const double price = 180;
  static const double regularCost = 100;
  static const double expressCost = 130;
  static const double holdingCost = 3;
  static const double goodwillCost = 20;
  static const double salvage = 0.6;
  static const double posFee = 15000;
  static const int regularLead = 2;
  static const int expressLead = 1;

  @override
  String get scenarioId => id;
  @override
  String get version => '1.0.0';
  @override
  int get roundCount => 6;
  @override
  String get roundUnit => 'Week';
  @override
  String get predictionMetric => 'endingInventory';

  @override
  List<MetricDef> get metrics => const [
        MetricDef('fillRate', 'Fill rate', MetricFormat.percent,
            headline: true,
            description: 'Share of customer demand served from stock.'),
        MetricDef('endingInventory', 'Ending inventory', MetricFormat.units,
            headline: true,
            higherIsBetter: false),
        MetricDef('profit', 'Weekly profit', MetricFormat.lakh,
            headline: true),
        MetricDef('bullwhip', 'Order variability ÷ demand variability',
            MetricFormat.number,
            headline: true,
            higherIsBetter: false,
            description: 'Above 1 means your orders swing more than '
                'demand — the bullwhip effect.'),
        MetricDef('cumulativeProfit', 'Cumulative profit', MetricFormat.lakh,
            headline: true),
        MetricDef('demand', 'Customer demand', MetricFormat.units),
        MetricDef('sales', 'Units sold', MetricFormat.units),
        MetricDef('lostSales', 'Lost sales', MetricFormat.units,
            higherIsBetter: false),
        MetricDef('ordered', 'Units ordered', MetricFormat.units),
        MetricDef('pipeline', 'On order (pipeline)', MetricFormat.units),
      ];

  @override
  List<String> get assumptions => [
        'Selling price ${formatRupees(price)} a unit.',
        'Regular supplier: ${formatRupees(regularCost)} a unit, arrives in '
            '$regularLead weeks. Express supplier: '
            '${formatRupees(expressCost)} a unit, arrives next week.',
        'Orders are paid when placed. Holding cost ₹3 per unit per week on '
            'ending stock.',
        'Demand you cannot serve is lost, with a ₹20 goodwill cost per unit '
            'on top of the lost margin.',
        'Sharing point-of-sale data with the regular supplier costs ₹15,000 '
            'a week and gives them early warning of disruptions.',
        'At the end of week 6, unsold stock and orders still arriving are '
            'cleared at 60% of the regular cost.',
        'Demand varies around its weekly level by up to ±8% (seeded). These '
            'are teaching assumptions.',
      ];

  @override
  List<String> get orderOfEvents => const [
        'Deliveries due this week arrive',
        'Customer demand is served from stock; unmet demand is lost',
        'Your new orders are placed and paid',
        'Holding cost is charged on ending stock',
        'Next week\'s deliveries are confirmed by suppliers',
      ];

  @override
  List<String> get debriefQuestions => const [
        'How did lead time change how far ahead you had to think when '
            'demand jumped?',
        'Did your orders swing more than customer demand? Why?',
        'When did express supply pay for itself, and when was it waste?',
        'What did the end of the season do to stock you had ordered at the '
            'peak?',
      ];

  @override
  String get memoPrompt =>
      'Write a replenishment policy memo (about 300 words) for next '
      'monsoon season: reorder rule, safety stock, use of the express '
      'supplier and data sharing. Support it with your fill-rate and '
      'inventory evidence.';

  @override
  TransferQuestion get transfer => const TransferQuestion(
        situation: 'A pharmacy chain sees cough-syrup sales rise 20% in one '
            'week during a cold snap. Store managers each raise their orders '
            'to the warehouse by 40% "to be safe", and the warehouse raises '
            'its order to the manufacturer by 70%.',
        question: 'What is the manufacturer most likely to see next?',
        options: [
          'A lasting 70% rise in true demand.',
          'An exaggerated spike in orders followed by a slump as stores sit '
              'on excess stock.',
          'No change, because consumer demand only rose 20%.',
          'Steady orders, because the warehouse buffers variability.',
        ],
        correctIndex: 1,
        explanation: 'Each tier amplifies the change it sees — the bullwhip '
            'effect. Once the cold snap ends, stores and the warehouse are '
            'overstocked and orders collapse.',
        prompt: 'Suggest two ways the chain could reduce the amplification.',
      );

  // ----------------------------------------------------------- conditions

  double _level(String c, int week) => c == 'alternative'
      ? const <double>[1000, 1500, 1600, 1700, 1500, 1100][week - 1]
      : const <double>[1000, 1000, 1800, 1850, 1700, 1150][week - 1];

  int _delayWeek(String c) => c == 'alternative' ? 5 : 4;
  int _shockWeek(String c) => c == 'alternative' ? 2 : 3;

  @override
  SimState initialState(String conditions, int seed) => {
        'inventory': 1500.0,
        'pipeline': [
          {'week': 1, 'qty': 1000.0, 'source': 'regular'},
          {'week': 2, 'qty': 1000.0, 'source': 'regular'},
        ],
        'pos': false,
        'demandHistory': [1000.0, 980.0, 1020.0, 1000.0],
        'orderHistory': [1000.0, 1000.0, 1000.0, 1000.0],
        'cumProfit': 0.0,
        'lastDemand': 1000.0,
      };

  @override
  Map<String, double> openingMetrics(SimState s) => {
        'fillRate': 1,
        'endingInventory': 1500,
        'profit': 0,
        'bullwhip': 1,
        'cumulativeProfit': 0,
        'demand': 1000,
        'sales': 1000,
        'lostSales': 0,
        'ordered': 1000,
        'pipeline': 2000,
      };

  double _pipelineQty(SimState s) => (s['pipeline'] as List)
      .fold<double>(0, (a, e) => a + d0((e as Map)['qty']));

  @override
  List<DecisionSpec> decisionSpecs(SimState s, int round, String conditions) {
    final hist = (s['orderHistory'] as List).cast<num>();
    return [
      DecisionSpec(
        id: 'orderRegular',
        group: 'Purchasing',
        label: 'Regular supplier order',
        help: '₹100 a unit, arrives in week ${round + regularLead}.',
        kind: DecisionKind.slider,
        min: 0,
        max: 4000,
        step: 50,
        format: MetricFormat.units,
        defaultValue: hist.last.toDouble().clamp(0, 4000).toDouble(),
        concept: 'lead-time',
      ),
      DecisionSpec(
        id: 'orderExpress',
        group: 'Purchasing',
        label: 'Express supplier order',
        help: '₹130 a unit, arrives in week ${round + expressLead}.',
        kind: DecisionKind.slider,
        min: 0,
        max: 2000,
        step: 50,
        format: MetricFormat.units,
        defaultValue: 0.0,
        concept: 'lead-time',
      ),
      if (round == 1)
        const DecisionSpec(
          id: 'sharePos',
          group: 'Collaboration',
          label: 'Share point-of-sale data with the regular supplier',
          help: '₹15,000 a week from now on. Suppliers that see your sales '
              'can plan around disruptions.',
          kind: DecisionKind.toggle,
          defaultValue: false,
          concept: 'bullwhip',
        ),
    ];
  }

  @override
  List<ValidationIssue> validate(
      SimState s, Decisions d, int round, String conditions) {
    final out = <ValidationIssue>[];
    final r = numOf(d, 'orderRegular'), e = numOf(d, 'orderExpress');
    if (r < 0 || r > 4000) {
      out.add(const ValidationIssue(
          Severity.error, 'Regular orders must be 0–4,000 units.',
          field: 'orderRegular'));
    }
    if (e < 0 || e > 2000) {
      out.add(const ValidationIssue(
          Severity.error, 'Express orders must be 0–2,000 units.',
          field: 'orderExpress'));
    }
    if (round == roundCount && r > 0) {
      out.add(const ValidationIssue(
          Severity.warning,
          'Regular orders placed in the final week arrive after the season '
          'and will be cleared at 60% of cost.'));
    }
    final position = d0(s['inventory']) + _pipelineQty(s) + r + e;
    if (position > d0(s['lastDemand']) * 5) {
      out.add(ValidationIssue(
          Severity.warning,
          'Stock plus everything on order would be '
          '${formatInt(position)} units — more than five weeks of current '
          'demand.'));
    }
    return out;
  }

  @override
  RoundBrief roundBrief(SimState s, int round, String conditions) {
    final demandHist = (s['demandHistory'] as List).cast<num>();
    final orders = (s['orderHistory'] as List).cast<num>();
    final pipeline = (s['pipeline'] as List).cast<Map>();
    final shock = _shockWeek(conditions);
    final delay = _delayWeek(conditions);
    final n = demandHist.length;
    final evidence = <EvidenceDoc>[
      EvidenceDoc(
        id: 'history',
        title: 'Demand and orders — recent weeks',
        type: 'Customer data',
        body: 'Customer demand and the orders you placed.',
        table: [
          ['Week', 'Demand', 'Your orders'],
          for (var i = math.max(0, n - 6); i < n; i++)
            [
              i < 4 ? 'Pre-season ${i + 1}' : 'Week ${i - 3}',
              formatInt(demandHist[i]),
              formatInt(orders[i]),
            ],
        ],
      ),
      EvidenceDoc(
        id: 'pipeline',
        title: 'Inventory position',
        type: 'Report',
        body: 'Stock on hand now and deliveries scheduled. Inventory '
            'position = on hand + on order.',
        table: [
          ['Item', 'Units'],
          ['On hand', formatInt(d0(s['inventory']))],
          for (final p in pipeline)
            [
              'Arriving week ${p['week']} (${p['source']})',
              formatInt(d0(p['qty'])),
            ],
          ['Inventory position',
            formatInt(d0(s['inventory']) + _pipelineQty(s))],
        ],
      ),
    ];
    final messages = <StakeholderMessage>[];
    final headlines = <String>[];
    var title = 'Pre-monsoon trading';
    var situation = 'You plan replenishment for Monsoon Shield, which '
        'distributes mosquito-repellent refills to pharmacies and grocers. '
        'Demand has been steady at about 1,000 units a week. Orders to the '
        'regular supplier take two weeks to arrive.';
    var tests = 'Whether you account for the order pipeline, not just stock '
        'on hand.';
    if (round < shock) {
      evidence.add(const EvidenceDoc(
        id: 'weather',
        title: 'Weather outlook',
        type: 'Market information',
        body: 'Simulated meteorological outlook: 70% chance the monsoon '
            'arrives one to two weeks early this year. In past seasons, '
            'refill demand rose 60–90% within a week of the rains.',
      ));
      headlines.add('Forecasters see an early monsoon over the west coast '
          '(simulated).');
    }
    if (round == shock) {
      title = 'The rains arrive early';
      situation = 'The monsoon has arrived and demand is surging. Retailers '
          'are calling for urgent deliveries.';
      tests = 'Reacting to a demand step without over-reacting.';
      messages.add(const StakeholderMessage('Vikram Joshi', 'Sales',
          'Every pharmacy wants double their usual order. We should order '
          'as much as we can!',
          subject: 'Demand surge', urgent: true));
      headlines.add('Monsoon onset brings heavy rain and a spike in '
          'vector-borne illness warnings (simulated).');
    } else if (round > shock && round < roundCount) {
      title = 'Peak season';
      situation = 'Demand remains elevated. Keep the shelves stocked without '
          'building a mountain of inventory for after the peak.';
      tests = 'Using the pipeline and safety stock rather than chasing the '
          'last week\'s demand.';
    }
    if (round == delay - 1 || round == delay) {
      final warned = s['pos'] == true;
      if (round == delay - 1 && warned) {
        messages.add(const StakeholderMessage('Regular supplier',
            'Account manager',
            'Because we see your sales data, we are flagging early: a '
            'packaging shortage may affect deliveries. We have reserved '
            'your volume, so your deliveries will arrive on time.',
            subject: 'Advance notice: packaging shortage'));
      }
      if (round == delay && !warned) {
        title = 'Supplier delay';
        situation = 'Your regular supplier has a packaging shortage. '
            'Deliveries due this week will arrive a week late.';
        tests = 'Responding to a supply disruption with the express '
            'option and the pipeline in view.';
        messages.add(const StakeholderMessage('Regular supplier',
            'Account manager',
            'Apologies — this week\'s delivery will slip by one week.',
            subject: 'Delivery delayed', urgent: true));
      }
    }
    if (round == roundCount) {
      title = 'The peak passes';
      situation = 'Rainfall is easing and retailers report slowing sales. '
          'This is the last week of the season: leftover stock and late '
          'deliveries will be cleared at 60% of cost.';
      tests = 'Winding down the pipeline before the season ends.';
      headlines.add('Rains ease across the region; retailers trim orders '
          '(simulated).');
    }
    return RoundBrief(
        title: title,
        situation: situation,
        tests: tests,
        evidence: evidence,
        messages: messages,
        headlines: headlines);
  }

  static double _std(List<num> xs) {
    if (xs.length < 2) return 0;
    final m = xs.fold<double>(0, (a, b) => a + b) / xs.length;
    final v =
        xs.fold<double>(0, (a, b) => a + (b - m) * (b - m)) / (xs.length - 1);
    return math.sqrt(v);
  }

  @override
  RoundResult simulate(
      SimState before, Decisions d, int round, String conditions, int seed) {
    final s = cloneState(before);
    final rng = SeededRandom(seed * 19 + round * 4243);
    if (round == 1) s['pos'] = boolOf(d, 'sharePos');
    final pos = s['pos'] == true;

    // Supplier delay pushes regular deliveries due this week to next week.
    final pipeline = (s['pipeline'] as List).cast<Map>().map((e) =>
        Map<String, dynamic>.from(e)).toList();
    if (round == _delayWeek(conditions) && !pos) {
      for (final p in pipeline) {
        if (p['week'] == round && p['source'] == 'regular') {
          p['week'] = round + 1;
        }
      }
    }
    final arriving = pipeline
        .where((p) => p['week'] == round)
        .fold<double>(0, (a, p) => a + d0(p['qty']));
    pipeline.removeWhere((p) => p['week'] == round);
    var inv = d0(s['inventory']) + arriving;

    final demand =
        (_level(conditions, round) * (1 + rng.range(-0.08, 0.08)))
            .roundToDouble();
    final sales = math.min(demand, inv);
    final lost = demand - sales;
    inv -= sales;

    final r = numOf(d, 'orderRegular'), e = numOf(d, 'orderExpress');
    if (r > 0) {
      pipeline.add({'week': round + regularLead, 'qty': r, 'source': 'regular'});
    }
    if (e > 0) {
      pipeline.add({'week': round + expressLead, 'qty': e, 'source': 'express'});
    }
    final purchase = r * regularCost + e * expressCost;
    final holding = inv * holdingCost;
    final goodwill = lost * goodwillCost;
    final fee = pos ? posFee : 0.0;
    final revenue = sales * price;
    var clearance = 0.0;
    var leftover = 0.0;
    if (round == roundCount) {
      leftover = inv +
          pipeline.fold<double>(0, (a, p) => a + d0(p['qty']));
      clearance = leftover * regularCost * salvage;
    }
    final profit = revenue - purchase - holding - goodwill - fee + clearance;

    final demandHist = [...(s['demandHistory'] as List).cast<num>(), demand];
    final orderHist =
        [...(s['orderHistory'] as List).cast<num>(), r + e];
    final seasonDemand = demandHist.sublist(4);
    final seasonOrders = orderHist.sublist(4);
    final sd = _std(seasonDemand);
    final bullwhip = seasonDemand.length < 2 || sd < 1
        ? 1.0
        : _std(seasonOrders) / sd;

    s['inventory'] = inv;
    s['pipeline'] = pipeline;
    s['demandHistory'] = demandHist;
    s['orderHistory'] = orderHist;
    s['cumProfit'] = d0(s['cumProfit']) + profit;
    s['lastDemand'] = demand;

    final pipeQty = pipeline.fold<double>(0, (a, p) => a + d0(p['qty']));
    final metrics = <String, double>{
      'fillRate': demand > 0 ? sales / demand : 1,
      'endingInventory': inv,
      'profit': profit,
      'bullwhip': double.parse(bullwhip.toStringAsFixed(2)),
      'cumulativeProfit': d0(s['cumProfit']),
      'demand': demand,
      'sales': sales,
      'lostSales': lost,
      'ordered': r + e,
      'pipeline': round == roundCount ? 0 : pipeQty,
      'arrived': arriving,
    };

    final ledger = <LedgerLine>[
      LedgerLine('Revenue (${formatInt(sales)} × ₹180)', revenue,
          isTotal: true),
      LedgerLine('Purchases placed this week', -purchase),
      LedgerLine('Holding cost', -holding),
      if (goodwill > 0) LedgerLine('Goodwill cost of lost sales', -goodwill),
      if (fee > 0) LedgerLine('Data-sharing fee', -fee),
      if (clearance > 0)
        LedgerLine('Clearance of ${formatInt(leftover)} leftover units',
            clearance),
      LedgerLine('Weekly profit', profit, isTotal: true),
    ];

    final outcome = <FeedbackItem>[
      FeedbackItem('${formatInt(arriving)} units arrived. Customers wanted '
          '${formatInt(demand)}; you served ${formatInt(sales)} '
          '(${formatPercent(metrics['fillRate']!, decimals: 0)}).'),
      FeedbackItem('You ordered ${formatInt(r)} regular and ${formatInt(e)} '
          'express units. Ending stock ${formatInt(inv)}; '
          '${formatInt(pipeQty)} on order.'),
    ];
    if (round == roundCount) {
      outcome.add(FeedbackItem('${formatInt(leftover)} units were left at '
          'season end and cleared for ${formatLakh(clearance)}, a loss of '
          '${formatLakh(leftover * regularCost * (1 - salvage))} against '
          'cost.'));
    }

    final concept = <FeedbackItem>[];
    if (lost > 0) {
      concept.add(FeedbackItem(
          'You lost ${formatInt(lost)} sales. With a two-week lead time, '
          'stock for this week had to be ordered two weeks ago: the order '
          'decision is about inventory position (stock + pipeline), not '
          'stock on hand.',
          conceptId: 'lead-time'));
    }
    if (bullwhip > 1.5 && seasonOrders.length >= 3) {
      concept.add(FeedbackItem(
          'Your orders have varied ${bullwhip.toStringAsFixed(1)}× as much '
          'as customer demand. Over-reacting to recent weeks is how the '
          'bullwhip effect starts.',
          conceptId: 'bullwhip'));
    }
    if (inv > demand * 1.5) {
      concept.add(FeedbackItem(
          'Ending stock covers ${(inv / math.max(demand, 1)).toStringAsFixed(1)} '
          'weeks of demand. Safety stock should match demand variability '
          'over the lead time, not the worst week you can imagine.',
          conceptId: 'safety-stock'));
    }
    if (e > 0 && lost == 0 && inv > e) {
      concept.add(FeedbackItem(
          'Express units cost ₹30 more each, but you ended the week with '
          'more stock than you expedited. Express supply pays only when it '
          'prevents lost sales.',
          conceptId: 'lead-time'));
    }
    if (concept.isEmpty) {
      concept.add(const FeedbackItem(
          'Order-up-to logic: order = expected demand over (lead time + 1 '
          'week) + safety stock − inventory position.',
          conceptId: 'safety-stock'));
    }

    final messages = <StakeholderMessage>[];
    if (lost > 200) {
      messages.add(const StakeholderMessage('Vikram Joshi', 'Sales',
          'Two chemist chains switched to a competitor brand this week after '
          'we ran out.',
          subject: 'Stock-outs'));
    }
    if (inv > 3000) {
      messages.add(const StakeholderMessage('Leela Menon', 'Warehouse',
          'We are running out of space. Pallets are in the aisles.',
          subject: 'Warehouse capacity'));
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
    final actual = result.metrics['endingInventory']!;
    if (predicted != null) {
      final gap = predicted - actual;
      if (gap > 500) {
        out.add(const FeedbackItem(
            'You expected more stock than you had. Did you count orders '
            'that had not arrived yet?',
            conceptId: 'lead-time'));
      } else if (gap < -500) {
        out.add(const FeedbackItem(
            'Stock ended higher than you expected. Was demand lower than '
            'you assumed, or did you forget a delivery in the pipeline?',
            conceptId: 'safety-stock'));
      }
    }
    final a = assumptions.toLowerCase();
    if (!a.contains('lead') && !a.contains('pipeline') && !a.contains('arriv')) {
      out.add(const FeedbackItem(
          'Your assumptions do not mention lead time or the pipeline. '
          'Which deliveries are you counting on?',
          conceptId: 'lead-time'));
    }
    return out;
  }
}
