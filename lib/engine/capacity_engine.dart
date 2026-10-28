import 'dart:math' as math;

import '../core/format.dart';
import '../core/seeded_random.dart';
import 'engine.dart';

/// "The Capacity Bottleneck" — a three-stage production line.
///
/// Order of events each week:
///  1. Stage capacities are set (base × completed improvements × events;
///     overtime adds to assembly only).
///  2. Released units join the queue before cutting.
///  3. Cutting, then assembly (rework first), then finishing process as many
///     queued units as their capacity allows; unprocessed units stay as WIP.
///  4. Finished units are inspected (if inspection is on): 80% of defects
///     are caught and sent back to assembly as rework.
///  5. Orders due (this week's demand + backlog) are shipped from finished
///     goods. Defective units that reach customers are returned and the
///     order goes back into backlog.
///  6. 15% of unfilled backlog is cancelled by customers.
///  7. Costs: materials on release, fixed labour, overtime, inspection,
///     improvement projects, holding cost on WIP and stock, returns handling.
///  8. Improvement projects funded this week add 15% capacity from next week.
class CapacityEngine extends ScenarioEngine {
  static const id = 'capacity-bottleneck';

  static const stages = ['cutting', 'assembly', 'finishing'];
  static const stageLabels = {
    'cutting': 'Cutting',
    'assembly': 'Assembly',
    'finishing': 'Finishing',
  };
  static const baseCap = {'cutting': 1200.0, 'assembly': 900.0, 'finishing': 1100.0};
  static const double price = 2000;
  static const double material = 800;
  static const double labour = 600000;
  static const double overtimeCostPerUnit = 400;
  static const double inspectionCost = 30000;
  static const double improvementCost = 300000;
  static const double improvementGain = 0.15;
  static const double holdingCost = 25;
  static const double returnHandling = 500;
  static const double baseDefect = 0.03;
  static const double defectPerOtPct = 0.003;
  static const double catchRate = 0.8;
  static const double cancelRate = 0.15;
  static const double baseDemandUnits = 1000;

  @override
  String get scenarioId => id;
  @override
  String get version => '1.0.3';
  @override
  int get roundCount => 5;
  @override
  String get roundUnit => 'Week';
  @override
  String get predictionMetric => 'throughput';

  @override
  List<MetricDef> get metrics => const [
        MetricDef('throughput', 'Good units delivered', MetricFormat.units,
            headline: true),
        MetricDef('profit', 'Weekly profit', MetricFormat.lakh, headline: true),
        MetricDef('wip', 'Work in process', MetricFormat.units,
            higherIsBetter: false, headline: true),
        MetricDef('leadTime', 'Lead time (Little\'s law)', MetricFormat.weeks,
            higherIsBetter: false,
            headline: true,
            description: 'WIP ÷ weekly throughput.'),
        MetricDef('serviceLevel', 'Orders filled', MetricFormat.percent,
            headline: true,
            description: 'Good units delivered ÷ orders due this week.'),
        MetricDef('backlog', 'Backlog', MetricFormat.units,
            higherIsBetter: false),
        MetricDef('defectRate', 'Defect rate', MetricFormat.percent,
            higherIsBetter: false),
        MetricDef('returns', 'Customer returns', MetricFormat.units,
            higherIsBetter: false),
        MetricDef('utilCutting', 'Cutting utilisation', MetricFormat.percent),
        MetricDef('utilAssembly', 'Assembly utilisation', MetricFormat.percent),
        MetricDef('utilFinishing', 'Finishing utilisation',
            MetricFormat.percent),
        MetricDef('cancelled', 'Orders cancelled', MetricFormat.units,
            higherIsBetter: false),
        MetricDef('cumulativeProfit', 'Cumulative profit', MetricFormat.lakh),
      ];

  @override
  List<String> get assumptions => [
        'Weekly capacity: cutting 1,200, assembly 900, finishing 1,100 units.',
        'Customer orders: about 1,000 units a week (±3%, seeded). Price '
            '${formatRupees(price)} per good unit delivered.',
        'Materials ${formatRupees(material)} per unit released; fixed labour '
            '${formatLakh(labour)} a week.',
        'Assembly overtime adds up to 25% capacity at ₹400 per extra unit '
            'of capacity scheduled, and raises the defect rate by 0.3 '
            'percentage points per 1% overtime (base 3%).',
        'Inspection costs ₹30,000 a week and catches 80% of defects before '
            'shipment; caught units are reworked in assembly.',
        'An improvement project costs ${formatLakh(improvementCost)} and '
            'permanently adds 15% capacity to one stage from the next week.',
        'Holding cost ₹25 per unit of WIP or finished stock per week; '
            'returns cost ₹500 each to handle plus the lost sale.',
        '15% of unfilled backlog is cancelled each week.',
        'These are teaching assumptions, not benchmarks.',
      ];

  @override
  List<String> get orderOfEvents => const [
        'Stage capacities set (improvements, breakdowns, overtime)',
        'Released units queue before cutting',
        'Cutting → assembly (rework first) → finishing, limited by capacity',
        'Inspection sends caught defects back to assembly',
        'Orders shipped from finished goods; escaped defects returned',
        '15% of remaining backlog cancelled',
        'Costs and profit calculated',
        'Funded improvements take effect next week',
      ];

  @override
  List<String> get debriefQuestions => const [
        'Which stage constrained throughput each week? Did it move, and did '
            'you notice when it did?',
        'Where did WIP accumulate, and what did that do to lead time?',
        'Did any improvement or overtime decision add capacity somewhere '
            'that was not the constraint?',
        'How did your overtime and inspection choices trade cost against '
            'quality?',
      ];

  @override
  String get memoPrompt =>
      'Write a recommendation (about 300 words) to the plant manager on how '
      'to manage capacity next month: where to invest, how much to release, '
      'and how to use overtime and inspection. Support it with evidence.';

  @override
  TransferQuestion get transfer => const TransferQuestion(
        situation:
            'A hospital outpatient clinic has three steps: registration '
            '(can handle 60 patients/hour), consultation (40/hour) and '
            'pharmacy (50/hour). Patients wait more than an hour. The '
            'administrator plans to add a second registration desk.',
        question: 'What is the most likely effect of the second registration '
            'desk?',
        options: [
          'Waiting time falls sharply because patients are registered faster.',
          'Little or no improvement in patients seen per hour; the queue '
              'simply moves to consultation.',
          'Pharmacy becomes the bottleneck immediately.',
          'Throughput doubles because registration capacity doubles.',
        ],
        correctIndex: 1,
        explanation:
            'Consultation (40/hour) is the constraint. Adding capacity at a '
            'non-bottleneck step does not increase system throughput; it '
            'moves waiting patients further down the process.',
        prompt: 'Recommend where the clinic should add capacity, and explain '
            'how you would know when the bottleneck has moved.',
      );

  Map<int, Map<String, double>> _events(String c) => c == 'alternative'
      ? {
          2: {'demand': 1.2},
          3: {'cutting': 0.6},
          5: {'assembly': 0.9},
        }
      : {
          2: {'finishing': 0.65},
          3: {'demand': 1.2},
          4: {'assembly': 0.9},
        };

  double _eventFactor(String c, int round, String key) =>
      _events(c)[round]?[key] ?? 1.0;

  Map<String, double> _capacities(SimState s, int round, String c) {
    final imp = (s['improvements'] as Map).cast<String, dynamic>();
    return {
      for (final st in stages)
        st: (baseCap[st]! *
                math.pow(1 + improvementGain, (imp[st] as num).toInt()) *
                _eventFactor(c, round, st))
            .roundToDouble(),
    };
  }

  @override
  SimState initialState(String conditions, int seed) => {
        'wipC': 0.0,
        'wipA': 300.0,
        'wipF': 100.0,
        'rework': 0.0,
        'fg': 200.0,
        'backlog': 0.0,
        'improvements': {'cutting': 0, 'assembly': 0, 'finishing': 0},
        'cumProfit': 0.0,
      };

  double _wip(SimState s) =>
      d0(s['wipC']) + d0(s['wipA']) + d0(s['wipF']) + d0(s['rework']);

  @override
  Map<String, double> openingMetrics(SimState s) => {
        'throughput': 900,
        'profit': 900 * price - 900 * material - labour,
        'wip': _wip(s),
        'leadTime': _wip(s) / 900,
        'serviceLevel': 0.9,
        'backlog': 0,
        'defectRate': baseDefect,
        'returns': 0,
        'utilCutting': 0.75,
        'utilAssembly': 1,
        'utilFinishing': 0.82,
        'cancelled': 0,
        'cumulativeProfit': 0,
      };

  @override
  List<DecisionSpec> decisionSpecs(SimState s, int round, String conditions) =>
      const [
        DecisionSpec(
          id: 'release',
          label: 'Units released into production',
          help: 'Materials (₹800/unit) are bought when units are released. '
              'Units the line cannot process wait as WIP.',
          kind: DecisionKind.slider,
          min: 0,
          max: 1500,
          step: 50,
          format: MetricFormat.units,
          defaultValue: 1000.0,
          concept: 'wip-littles-law',
        ),
        DecisionSpec(
          id: 'overtime',
          unit: '%',
          label: 'Assembly overtime (% of capacity)',
          help: 'Adds assembly capacity at ₹400 per extra unit, and raises '
              'the defect rate.',
          kind: DecisionKind.slider,
          min: 0,
          max: 25,
          step: 5,
          format: MetricFormat.number,
          defaultValue: 0.0,
          concept: 'bottleneck',
        ),
        DecisionSpec(
          id: 'improvement',
          label: 'Fund an improvement project',
          help: '₹3.0 L. Adds 15% capacity to one stage from next week.',
          kind: DecisionKind.choice,
          options: [
            ChoiceOption('none', 'None'),
            ChoiceOption('cutting', 'Cutting'),
            ChoiceOption('assembly', 'Assembly'),
            ChoiceOption('finishing', 'Finishing'),
          ],
          defaultValue: 'none',
          concept: 'bottleneck',
        ),
        DecisionSpec(
          id: 'inspection',
          label: 'Final inspection',
          help: '₹30,000 a week. Catches 80% of defects before they reach '
              'customers.',
          kind: DecisionKind.toggle,
          defaultValue: true,
          concept: 'quality-cost',
        ),
      ];

  @override
  Decisions defaultDecisions(SimState state, int round, String conditions,
      {Decisions? previous}) {
    final d = super.defaultDecisions(state, round, conditions,
        previous: previous);
    // A project is a one-off spend; don't carry it into the next week.
    d['improvement'] = 'none';
    if (previous != null && previous['inspection'] is bool) {
      d['inspection'] = previous['inspection'];
    }
    return d;
  }

  @override
  List<ValidationIssue> validate(
      SimState s, Decisions d, int round, String conditions) {
    final out = <ValidationIssue>[];
    final release = numOf(d, 'release');
    final ot = numOf(d, 'overtime');
    if (release < 0 || release > 1500 || release % 1 != 0) {
      out.add(const ValidationIssue(Severity.error,
          'Release must be a whole number between 0 and 1,500 units.',
          field: 'release'));
    }
    if (ot < 0 || ot > 25) {
      out.add(const ValidationIssue(
          Severity.error, 'Overtime must be between 0% and 25%.',
          field: 'overtime'));
    }
    if (!['none', ...stages].contains(d['improvement'])) {
      out.add(const ValidationIssue(
          Severity.error, 'Select an improvement option.',
          field: 'improvement'));
    }
    if (ot >= 20) {
      out.add(const ValidationIssue(Severity.warning,
          'High overtime raises the modeled defect rate noticeably.'));
    }
    if (release == 0) {
      out.add(const ValidationIssue(Severity.warning,
          'Releasing nothing will starve the line once current WIP runs out.'));
    }
    return out;
  }

  @override
  RoundBrief roundBrief(SimState s, int round, String conditions) {
    final caps = _capacities(s, round, conditions);
    final demandFactor = _eventFactor(conditions, round, 'demand');
    final imp = (s['improvements'] as Map).cast<String, dynamic>();
    final evidence = <EvidenceDoc>[
      EvidenceDoc(
        id: 'line',
        title: 'Line status — Week $round',
        type: 'Report',
        body: 'Capacity this week (before overtime) and units waiting.',
        table: [
          ['Stage', 'Capacity', 'Waiting before stage', 'Projects done'],
          for (final st in stages)
            [
              stageLabels[st]!,
              formatInt(caps[st]!),
              formatInt(st == 'cutting'
                  ? d0(s['wipC'])
                  : st == 'assembly'
                      ? d0(s['wipA']) + d0(s['rework'])
                      : d0(s['wipF'])),
              '${imp[st]}',
            ],
        ],
      ),
      EvidenceDoc(
        id: 'orders',
        title: 'Order book',
        type: 'Customer data',
        body: 'Orders due this week and stock available to ship.',
        table: [
          ['Item', 'Units'],
          ['New orders expected', '≈ ${formatInt(baseDemandUnits * demandFactor)}'],
          ['Backlog from previous weeks', formatInt(d0(s['backlog']))],
          ['Finished goods in stock', formatInt(d0(s['fg']))],
          ['Rework waiting', formatInt(d0(s['rework']))],
        ],
      ),
      const EvidenceDoc(
        id: 'quality',
        title: 'Quality report',
        type: 'Report',
        body: 'Base defect rate is 3%. Supervisors note that defects rise '
            'when assembly runs long overtime shifts. Inspection catches '
            'most, but not all, defects.',
      ),
    ];
    final messages = <StakeholderMessage>[];
    var title = 'A normal week';
    var situation = 'You manage the line at Corvex Furniture, assembling '
        'flat-pack desks. Orders are steady at about 1,000 a week. Decide how '
        'much to release, whether to use overtime, and where to invest.';
    var tests = 'Whether you can identify the constraint.';
    if (_eventFactor(conditions, round, 'finishing') < 1) {
      title = 'Finishing breakdown';
      situation = 'A spray booth in finishing has failed. Finishing capacity '
          'is down 35% this week.';
      tests = 'Whether you notice the bottleneck has moved.';
      messages.add(const StakeholderMessage('Dev Kapoor', 'Maintenance lead',
          'The booth will be back next week. Until then finishing can do '
          'roughly 715 units.'));
    }
    if (_eventFactor(conditions, round, 'cutting') < 1) {
      title = 'Cutting saw failure';
      situation = 'The main saw in cutting has failed. Cutting capacity is '
          'down 40% this week.';
      tests = 'Whether you notice the bottleneck has moved.';
      messages.add(const StakeholderMessage('Dev Kapoor', 'Maintenance lead',
          'Cutting can manage about 720 units this week. The repair will be '
          'done by next week.'));
    }
    if (demandFactor > 1) {
      title = 'Demand surge';
      situation = 'A retailer promotion means about 20% more orders this '
          'week.';
      tests = 'Whether you add capacity where it raises throughput.';
      messages.add(const StakeholderMessage('Priya Nair', 'Customer service',
          'Customers are asking for delivery this week. Late orders may be '
          'cancelled.'));
    }
    if (_eventFactor(conditions, round, 'assembly') < 1) {
      title = 'Absenteeism in assembly';
      situation = 'Seasonal illness means assembly capacity is 10% lower '
          'this week.';
      tests = 'Managing the constraint under strain.';
      messages.add(const StakeholderMessage('Sunil Rao', 'Assembly supervisor',
          'We are short-staffed. I can ask the team for overtime, but people '
          'are already tired.'));
    }
    if (round == roundCount) {
      situation = '$situation This is the final week — leave the line in a '
          'state you could hand over.';
    }
    return RoundBrief(
        title: title,
        situation: situation,
        tests: tests,
        evidence: evidence,
        messages: messages);
  }

  String _bottleneck(Map<String, double> effectiveCaps) {
    var best = stages.first;
    for (final st in stages) {
      if (effectiveCaps[st]! < effectiveCaps[best]!) best = st;
    }
    return best;
  }

  @override
  RoundResult simulate(
      SimState before, Decisions d, int round, String conditions, int seed) {
    final s = cloneState(before);
    final rng = SeededRandom(seed * 13 + round * 15485863);
    final noise = rng.range(-0.03, 0.03);
    final release = numOf(d, 'release').roundToDouble();
    final otPct = numOf(d, 'overtime');
    final improvement = strOf(d, 'improvement', 'none');
    final inspection = d['inspection'] != false;

    final caps = _capacities(s, round, conditions);
    final otUnits = (caps['assembly']! * otPct / 100).roundToDouble();
    final eff = {...caps, 'assembly': caps['assembly']! + otUnits};
    final defectRate = baseDefect + defectPerOtPct * otPct;
    final openingWip = _wip(s);

    // Cutting.
    var wipC = d0(s['wipC']) + release;
    final cut = math.min(wipC, eff['cutting']!);
    wipC -= cut;
    // Assembly (rework first).
    var wipA = d0(s['wipA']) + cut;
    var rework = d0(s['rework']);
    final reworkDone = math.min(rework, eff['assembly']!);
    rework -= reworkDone;
    final newAssembled = math.min(wipA, eff['assembly']! - reworkDone);
    wipA -= newAssembled;
    final assembled = reworkDone + newAssembled;
    // Finishing.
    var wipF = d0(s['wipF']) + assembled;
    final finished = math.min(wipF, eff['finishing']!);
    wipF -= finished;
    // Inspection.
    final defects = finished * defectRate;
    final caught = inspection ? (defects * catchRate).roundToDouble() : 0.0;
    rework += caught;
    var fg = d0(s['fg']) + finished - caught;
    // Shipping.
    final demand =
        (baseDemandUnits * _eventFactor(conditions, round, 'demand') * (1 + noise))
            .roundToDouble();
    final due = demand + d0(s['backlog']);
    final shipped = math.min(fg, due);
    fg -= shipped;
    final escapeRate = defectRate * (inspection ? (1 - catchRate) : 1);
    final returns = (shipped * escapeRate).roundToDouble();
    final delivered = shipped - returns;
    var backlog = due - delivered;
    final cancelled = (backlog * cancelRate).roundToDouble();
    backlog -= cancelled;

    // Costs.
    final revenue = delivered * price;
    final materials = release * material;
    final otCost = otUnits * overtimeCostPerUnit;
    final inspCost = inspection ? inspectionCost : 0.0;
    final impCost = improvement == 'none' ? 0.0 : improvementCost;
    final wipNow = wipC + wipA + wipF + rework;
    final holding = (wipNow + fg) * holdingCost;
    final returnCost = returns * returnHandling;
    final profit = revenue -
        materials -
        labour -
        otCost -
        inspCost -
        impCost -
        holding -
        returnCost;

    if (improvement != 'none') {
      final imp = (s['improvements'] as Map).cast<String, dynamic>();
      imp[improvement] = (imp[improvement] as num).toInt() + 1;
      s['improvements'] = imp;
    }
    s['wipC'] = wipC;
    s['wipA'] = wipA;
    s['wipF'] = wipF;
    s['rework'] = rework;
    s['fg'] = fg;
    s['backlog'] = backlog;
    s['cumProfit'] = d0(s['cumProfit']) + profit;

    final bottleneck = _bottleneck(eff);
    final metrics = <String, double>{
      'throughput': delivered,
      'profit': profit,
      'wip': wipNow,
      'leadTime': delivered > 0 ? wipNow / delivered : wipNow / 1,
      'serviceLevel': due > 0 ? math.min(1, delivered / due) : 1,
      'backlog': backlog,
      'defectRate': defectRate,
      'returns': returns,
      'utilCutting': eff['cutting']! > 0 ? cut / eff['cutting']! : 0,
      'utilAssembly': eff['assembly']! > 0 ? assembled / eff['assembly']! : 0,
      'utilFinishing':
          eff['finishing']! > 0 ? finished / eff['finishing']! : 0,
      'cancelled': cancelled,
      'cumulativeProfit': d0(s['cumProfit']),
      'demand': demand,
      'bottleneckIndex': stages.indexOf(bottleneck).toDouble(),
      'released': release,
      'finishedGoods': fg,
      'caught': caught,
    };

    final ledger = <LedgerLine>[
      LedgerLine('Revenue (${formatInt(delivered)} good units)', revenue,
          isTotal: true),
      LedgerLine('Materials released', -materials),
      LedgerLine('Labour', -labour),
      LedgerLine('Overtime', -otCost),
      LedgerLine('Inspection', -inspCost),
      LedgerLine('Improvement project', -impCost),
      LedgerLine('Holding cost (WIP and stock)', -holding),
      LedgerLine('Returns handling', -returnCost),
      LedgerLine('Profit', profit, isTotal: true),
    ];

    final outcome = <FeedbackItem>[
      FeedbackItem('The line delivered ${formatInt(delivered)} good units '
          'against ${formatInt(due)} due (${formatInt(demand)} new orders).'),
      FeedbackItem('WIP moved from ${formatInt(openingWip)} to '
          '${formatInt(wipNow)} units; estimated lead time is now '
          '${metrics['leadTime']!.toStringAsFixed(1)} weeks.'),
      FeedbackItem('${stageLabels[bottleneck]} had the lowest effective '
          'capacity (${formatInt(eff[bottleneck]!)} units) and limited '
          'output.'),
    ];
    if (returns > 0) {
      outcome.add(FeedbackItem('${formatInt(returns)} defective units reached '
          'customers and were returned.'));
    }
    if (cancelled > 0) {
      outcome.add(FeedbackItem('${formatInt(cancelled)} backlogged orders '
          'were cancelled.'));
    }

    final concept = <FeedbackItem>[
      FeedbackItem(
          'Throughput is set by the constraint: ${stageLabels[bottleneck]} '
          'this week. An hour lost at the bottleneck is an hour lost for the '
          'whole system.',
          conceptId: 'bottleneck'),
    ];
    if (otUnits > 0 && bottleneck != 'assembly') {
      concept.add(FeedbackItem(
          'Overtime added capacity in assembly, but assembly was not the '
          'constraint this week, so it raised cost without raising '
          'throughput.',
          conceptId: 'bottleneck'));
    }
    if (improvement != 'none') {
      final nextCaps = _capacities(s, round + 1, conditions);
      final nextBottleneck = _bottleneck(nextCaps);
      concept.add(FeedbackItem(
          improvement == bottleneck || improvement == nextBottleneck
              ? 'You invested in ${stageLabels[improvement]}, a constraint '
                  'stage. Check next week whether the bottleneck moves.'
              : 'You invested in ${stageLabels[improvement]}, which is not '
                  'the constraint. Extra capacity there will not raise '
                  'throughput unless the bottleneck moves.',
          conceptId: 'bottleneck'));
    }
    if (wipNow > openingWip * 1.2 && wipNow > 300) {
      concept.add(const FeedbackItem(
          'Releasing more than the constraint can process builds WIP. By '
          'Little\'s law, lead time = WIP ÷ throughput, so customers wait '
          'longer and holding costs rise.',
          conceptId: 'wip-littles-law'));
    }
    if (cut < eff['cutting']! * 0.9 && assembled < eff['assembly']! * 0.95 &&
        bottleneck == 'assembly') {
      concept.add(const FeedbackItem(
          'The constraint was starved: not enough work reached it to use its '
          'full capacity. Keep a small buffer in front of the bottleneck.',
          conceptId: 'bottleneck'));
    }
    if (otPct > 0 || !inspection) {
      concept.add(FeedbackItem(
          'Defect rate was ${formatPercent(defectRate)}. '
          '${inspection ? 'Inspection caught ${formatInt(caught)} units for rework, consuming assembly capacity.' : 'Without inspection, defects reached customers as returns.'}',
          conceptId: 'quality-cost'));
    }

    final messages = <StakeholderMessage>[];
    if (returns > 20) {
      messages.add(const StakeholderMessage('Priya Nair', 'Customer service',
          'Returns are rising. Customers are posting reviews about faulty '
          'desks.'));
    }
    if (wipNow > 800) {
      messages.add(const StakeholderMessage('Sunil Rao', 'Assembly supervisor',
          'The floor is crowded with half-built desks. It is getting hard to '
          'find parts.'));
    }
    if (otPct >= 20) {
      messages.add(const StakeholderMessage('Sunil Rao', 'Assembly supervisor',
          'The team has done a lot of overtime. Mistakes are creeping in.'));
    }
    if (cancelled > 50) {
      messages.add(const StakeholderMessage('Priya Nair', 'Customer service',
          'Some customers have given up waiting and cancelled.'));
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
    final actual = result.metrics['throughput']!;
    if (predicted != null) {
      final gap = predicted - actual;
      final released = numOf(decisions, 'release');
      if (gap > 80 && predicted >= released * 0.9) {
        out.add(const FeedbackItem(
            'Your forecast assumed output would roughly equal what you '
            'released. Output is limited by the slowest stage, not by '
            'release.',
            conceptId: 'bottleneck'));
      } else if (gap > 80) {
        out.add(const FeedbackItem(
            'Throughput fell short of your forecast. Which stage did you '
            'assume was the constraint?',
            conceptId: 'bottleneck'));
      } else if (gap < -80) {
        out.add(const FeedbackItem(
            'Throughput beat your forecast. Did WIP already in the system '
            'help, and will that continue?'));
      }
    }
    if (assumptions.toLowerCase().contains('overtime') &&
        !assumptions.toLowerCase().contains('defect') &&
        !assumptions.toLowerCase().contains('quality')) {
      out.add(const FeedbackItem(
          'You mention overtime but not its quality risk. State what you '
          'expect to happen to defects.',
          conceptId: 'quality-cost'));
    }
    return out;
  }
}
