import 'dart:math' as math;

import '../core/format.dart';
import '../core/seeded_random.dart';
import 'engine.dart';

/// "Survive the Next Six Months" — runway, growth efficiency and
/// fundraising for an early-stage software start-up.
///
/// The student is the founder-CEO of ShelfWise, a fictional subscription
/// app that helps small retailers manage stock. Each month they set hiring,
/// marketing and price, and decide when to raise money. Burn, runway, MRR
/// growth and dilution respond.
class StartupEngine extends ScenarioEngine {
  static const id = 'survive-six-months';

  static const double engSalary = 150000;
  static const double salesSalary = 100000;
  static const double otherPayroll = 400000;
  static const double opex = 500000;
  static const double recruiting = 50000;
  static const double raiseAmount = 30000000;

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
  String get predictionMetric => 'cash';

  @override
  List<MetricDef> get metrics => const [
        MetricDef('cash', 'Cash in bank', MetricFormat.lakh, headline: true),
        MetricDef('runway', 'Runway (months)', MetricFormat.number,
            headline: true,
            description: 'Cash ÷ this month\'s net burn.'),
        MetricDef('mrr', 'Monthly recurring revenue', MetricFormat.lakh,
            headline: true),
        MetricDef('mrrGrowth', 'MRR growth', MetricFormat.percent,
            headline: true),
        MetricDef('burnMultiple', 'Burn multiple', MetricFormat.number,
            headline: true,
            higherIsBetter: false,
            description: 'Net burn ÷ net new MRR. Below 2 is efficient; '
                'above 3 worries investors.'),
        MetricDef('netBurn', 'Net burn', MetricFormat.lakh,
            higherIsBetter: false),
        MetricDef('customers', 'Paying customers', MetricFormat.number),
        MetricDef('churn', 'Monthly churn', MetricFormat.percent,
            higherIsBetter: false),
        MetricDef('headcount', 'Headcount', MetricFormat.number),
        MetricDef('founderStake', 'Founders\' ownership', MetricFormat.percent),
      ];

  @override
  List<String> get assumptions => [
        'Salaries: engineers ${formatRupees(engSalary)}, sales '
            '${formatRupees(salesSalary)} a month (plus 10% commission on new '
            'MRR). Other team and operating costs '
            '${formatLakh(otherPayroll + opex)} a month.',
        'Hiring costs ₹50,000 per person. New sales hires are half as '
            'productive in their first month. Letting someone go costs one '
            'month\'s salary.',
        'New customers come from sales reps (about 10 each a month), '
            'marketing (diminishing returns) and referrals (2% of customers).',
        'Monthly churn starts at 3% and falls as engineering improves the '
            'product (−0.3 points per engineer above 5, floor 1.5%).',
        'Price ₹2,000 a month per customer at the start. A higher price '
            'lowers new sign-ups and raises churn slightly.',
        'A funding round takes two months, distracts the founder (−15% new '
            'customers while it runs) and is priced on growth: pre-money '
            'valuation = annualised MRR × 6 at ≥8% monthly growth, × 4 at '
            '4–8%, × 2.5 below that.',
        'Results vary by ±10% (seeded). These are teaching assumptions.',
      ];

  @override
  List<String> get orderOfEvents => const [
        'Hiring and exits take effect',
        'New customers sign up; existing customers churn',
        'Revenue is collected and costs are paid',
        'Funding closes if a round has run for two months',
        'Burn, runway and growth are calculated',
      ];

  @override
  List<String> get debriefQuestions => const [
        'When did you start fundraising, and how much runway did you have '
            'left at that point?',
        'Which hires paid for themselves within the six months, and how '
            'can you tell?',
        'How did your burn multiple change, and what drove it?',
        'What would you do differently with the same starting cash?',
      ];

  @override
  String get memoPrompt =>
      'Write an update to your investors (about 300 words): where the '
      'business stands, the runway plan, the next hires and what the next '
      'round depends on. Use your MRR, burn and churn evidence.';

  @override
  TransferQuestion get transfer => const TransferQuestion(
        situation: 'A start-up has ₹90 L in the bank and burns ₹15 L a '
            'month. Raising a round typically takes four to six months.',
        question: 'When should it start raising?',
        options: [
          'When cash falls to about ₹15 L, to keep its options open.',
          'Now, or very soon: with six months of runway, a slow raise could '
              'leave it with no negotiating power.',
          'Only after reaching profitability.',
          'It does not matter as long as growth is strong.',
        ],
        correctIndex: 1,
        explanation: 'Runway is six months and a round takes four to six. '
            'Starting late means negotiating when investors know you are '
            'nearly out of cash, which costs valuation — or the company.',
        prompt: 'What could the start-up change to extend runway while it '
            'raises?',
      );

  static String _x(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  int _churnShock(String c) => c == 'alternative' ? 4 : 3;
  int _paymentDelay(String c) => c == 'alternative' ? 2 : 5;

  @override
  SimState initialState(String conditions, int seed) => {
        'cash': 4000000.0,
        'customers': 750.0,
        'price': 2000.0,
        'eng': 5.0,
        'sales': 3.0,
        'newSales': 0.0,
        'raiseStart': 0,
        'raised': false,
        'founderStake': 0.7,
        'lastMrr': 1500000.0,
        'deferred': 0.0,
        'mrrHistory': [1300000.0, 1400000.0, 1500000.0],
      };

  @override
  Map<String, double> openingMetrics(SimState s) => {
        'cash': 4000000,
        'runway': 6.0,
        'mrr': 1500000,
        'mrrGrowth': 0.071,
        'burnMultiple': 6.7,
        'netBurn': 670000,
        'customers': 750,
        'churn': 0.03,
        'headcount': 12,
        'founderStake': 0.7,
      };

  @override
  List<DecisionSpec> decisionSpecs(SimState s, int round, String conditions) {
    final raising = (s['raiseStart'] as num) > 0 || s['raised'] == true;
    return [
      const DecisionSpec(
        id: 'hireEng',
        group: 'Team',
        label: 'Engineers: hire (+) or let go (−)',
        help: 'Engineers improve the product and reduce churn.',
        kind: DecisionKind.slider,
        min: -2,
        max: 4,
        step: 1,
        defaultValue: 0.0,
        concept: 'runway-burn',
      ),
      const DecisionSpec(
        id: 'hireSales',
        group: 'Team',
        label: 'Sales reps: hire (+) or let go (−)',
        help: 'Each rep signs about 10 customers a month once ramped.',
        kind: DecisionKind.slider,
        min: -2,
        max: 4,
        step: 1,
        defaultValue: 0.0,
        concept: 'saas-unit-economics',
      ),
      const DecisionSpec(
        id: 'marketing',
        group: 'Growth',
        label: 'Marketing spend',
        help: 'Digital campaigns and retailer events. Returns diminish.',
        kind: DecisionKind.slider,
        min: 0,
        max: 1000000,
        step: 50000,
        format: MetricFormat.lakh,
        defaultValue: 200000.0,
        concept: 'saas-unit-economics',
      ),
      DecisionSpec(
        id: 'price',
        group: 'Growth',
        label: 'Monthly price per customer',
        help: 'Applies to all customers from this month.',
        kind: DecisionKind.slider,
        min: 1500,
        max: 3000,
        step: 100,
        format: MetricFormat.rupees,
        defaultValue: d0(s['price']),
        concept: 'saas-unit-economics',
      ),
      if (!raising && round <= 5)
        const DecisionSpec(
          id: 'startRaise',
          group: 'Funding',
          label: 'Start a funding round this month?',
          help: 'Closes in two months, priced on your growth. The founder '
              'will spend less time selling while it runs.',
          kind: DecisionKind.toggle,
          defaultValue: false,
          concept: 'fundraising-dilution',
        ),
    ];
  }

  @override
  List<ValidationIssue> validate(
      SimState s, Decisions d, int round, String conditions) {
    final out = <ValidationIssue>[];
    final eng = d0(s['eng']) + numOf(d, 'hireEng');
    final sales = d0(s['sales']) + numOf(d, 'hireSales');
    if (eng < 2) {
      out.add(const ValidationIssue(Severity.error,
          'Keep at least two engineers to run the product.',
          field: 'hireEng'));
    }
    if (sales < 0) {
      out.add(const ValidationIssue(
          Severity.error, 'You cannot let go more reps than you have.',
          field: 'hireSales'));
    }
    final hires = math.max(0, numOf(d, 'hireEng')) +
        math.max(0, numOf(d, 'hireSales'));
    if (hires > 0 && d0(s['cash']) < 1500000 && s['raised'] != true) {
      out.add(const ValidationIssue(Severity.warning,
          'Hiring now increases burn with less than ₹15 L in the bank.'));
    }
    return out;
  }

  double _burnEstimate(SimState s) =>
      d0(s['eng']) * engSalary +
      d0(s['sales']) * salesSalary +
      otherPayroll +
      opex +
      200000 -
      d0(s['lastMrr']);

  @override
  RoundBrief roundBrief(SimState s, int round, String conditions) {
    final hist = (s['mrrHistory'] as List).cast<num>();
    final burn = _burnEstimate(s);
    final evidence = <EvidenceDoc>[
      EvidenceDoc(
        id: 'dashboard',
        title: 'Investor dashboard',
        type: 'Report',
        body: 'Key numbers at the start of the month.',
        table: [
          ['Metric', 'Value'],
          ['Cash', formatLakh(d0(s['cash']))],
          ['MRR', formatLakh(d0(s['lastMrr']))],
          ['Customers', formatInt(d0(s['customers']))],
          ['Price', formatRupees(d0(s['price']))],
          ['Engineers / sales reps',
            '${formatInt(d0(s['eng']))} / ${formatInt(d0(s['sales']))}'],
          ['Net burn at current plan (est.)', formatLakh(burn)],
          ['Runway at current burn',
            burn > 0 ? '${(d0(s['cash']) / burn).toStringAsFixed(1)} months'
                : 'Profitable'],
          ['Founders\' ownership', formatPercent(d0(s['founderStake']))],
        ],
      ),
      EvidenceDoc(
        id: 'mrr',
        title: 'MRR history',
        type: 'Financial statement',
        body: 'Monthly recurring revenue.',
        table: [
          ['Month', 'MRR', 'Growth'],
          for (var i = 0; i < hist.length; i++)
            [
              i < 3 ? 'Before (${i - 3})' : 'Month ${i - 2}',
              formatLakh(hist[i]),
              i == 0 ? '—' : formatPercent(hist[i] / hist[i - 1] - 1),
            ],
        ],
      ),
      const EvidenceDoc(
        id: 'benchmarks',
        title: 'Seed-stage benchmarks',
        type: 'Market information',
        body: 'What investors in this simulation look for at seed to '
            'Series A: monthly MRR growth of 8% or more, burn multiple below '
            '2, and at least 9 months of runway after the raise. Rounds '
            'take about two months.',
      ),
    ];
    final messages = <StakeholderMessage>[];
    final headlines = <String>[];
    var title = 'Six months to prove it';
    var situation = 'You are the founder-CEO of ShelfWise, a stock-'
        'management app for small retailers. You have '
        '${formatLakh(d0(s['cash']))} in the bank and growing revenue, but '
        'you burn more than you earn. Decide hiring, marketing, price and '
        'when to raise.';
    var tests = 'Whether you connect hiring to runway and growth efficiency.';
    if (round == 1) {
      messages.add(const StakeholderMessage('Sanjay Iyer', 'Lead angel',
          'Investors are more selective this year. Show efficient growth '
          'before you raise, but don\'t leave it too late.',
          subject: 'Advice on timing'));
      headlines.add('Seed funding volumes stay below their peak as '
          'investors favour capital efficiency (simulated).');
    }
    if (round == _churnShock(conditions)) {
      title = 'A big customer group leaves';
      situation = 'A regional retail association that brought in about 8% '
          'of your customers has switched to a bundled competitor. They '
          'will cancel this month.';
      tests = 'Responding to churn without panic-cutting the product team.';
      messages.add(const StakeholderMessage('Neha Rao', 'Customer success',
          'They said our app was missing the billing integration their '
          'members need.',
          subject: 'Association cancellation', urgent: true));
    }
    if (round == _paymentDelay(conditions)) {
      title = 'Payment settlement delay';
      situation = 'Your payment partner is holding half of this month\'s '
          'collections for a compliance review. You will receive them next '
          'month.';
      tests = 'Managing short-term cash when runway is thin.';
      messages.add(const StakeholderMessage('Payment partner', 'Operations',
          'Settlements are delayed due to a routine review. Funds will be '
          'released next cycle.',
          subject: 'Settlement on hold', urgent: true));
      headlines.add('Regulator tightens payment-aggregator compliance '
          'checks (simulated).');
    }
    final started = s['raiseStart'] as num;
    if (started > 0 && s['raised'] != true) {
      messages.add(StakeholderMessage('Sanjay Iyer', 'Lead angel',
          'The round started in month $started will close in month '
          '${started + 2}. Investors are watching this month\'s growth.',
          subject: 'Round in progress'));
    }
    if (d0(s['cash']) < 1500000 && s['raised'] != true) {
      messages.add(const StakeholderMessage('Finance', 'Bookkeeper',
          'Cash is below ₹15 L. Payroll is the biggest outflow.',
          subject: 'Low cash warning', urgent: true));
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
    final rng = SeededRandom(seed * 41 + round * 2953);
    final openingCash = d0(s['cash']);
    var cash = openingCash;
    final ledger = <LedgerLine>[
      LedgerLine('Opening cash', openingCash, isTotal: true)
    ];

    // 1. Team changes.
    final hEng = numOf(d, 'hireEng'), hSales = numOf(d, 'hireSales');
    final hiringCost = (math.max(0, hEng) + math.max(0, hSales)) * recruiting;
    final severance = math.max(0, -hEng) * engSalary +
        math.max(0, -hSales) * salesSalary;
    final eng = d0(s['eng']) + hEng;
    final salesReps = d0(s['sales']) + hSales;
    final ramping = math.max(0.0, hSales);

    // Fundraising.
    if (boolOf(d, 'startRaise') && (s['raiseStart'] as num) == 0) {
      s['raiseStart'] = round;
    }
    final raiseStart = (s['raiseStart'] as num).toInt();
    final distracted =
        raiseStart > 0 && s['raised'] != true && round < raiseStart + 2;

    // 2. Customers.
    final price = numOf(d, 'price', 2000);
    final priceFactor = math.pow(price / 2000, -1.2).toDouble();
    final productive = salesReps - ramping * 0.5;
    var newCust = (productive * 10 +
            30 * math.log(1 + numOf(d, 'marketing') / lakh) +
            d0(s['customers']) * 0.02) *
        priceFactor *
        (distracted ? 0.85 : 1) *
        (1 + rng.range(-0.1, 0.1));
    newCust = newCust.roundToDouble();
    var churn = (0.03 - 0.003 * (eng - 5)).clamp(0.015, 0.06).toDouble();
    churn += (price - 2000) / 1000 * 0.01;
    churn = churn.clamp(0.01, 0.08).toDouble();
    var lost = (d0(s['customers']) * churn).roundToDouble();
    var shockLost = 0.0;
    if (round == _churnShock(conditions)) {
      shockLost = (d0(s['customers']) * 0.08).roundToDouble();
      lost += shockLost;
    }
    final customers = d0(s['customers']) + newCust - lost;
    final mrr = customers * price;
    final prevMrr = d0(s['lastMrr']);
    final newMrr = newCust * price;

    // 3. Cash.
    var collected = mrr + d0(s['deferred']);
    var deferred = 0.0;
    if (round == _paymentDelay(conditions)) {
      deferred = mrr / 2;
      collected -= deferred;
    }
    final payroll = eng * engSalary + salesReps * salesSalary + otherPayroll;
    final commission = newMrr * 0.10;
    final marketing = numOf(d, 'marketing');
    cash += collected -
        payroll -
        commission -
        marketing -
        opex -
        hiringCost -
        severance;
    ledger.addAll([
      LedgerLine('Subscription collections', collected),
      LedgerLine('Payroll', -payroll),
      LedgerLine('Sales commission', -commission),
      LedgerLine('Marketing', -marketing),
      LedgerLine('Other operating costs', -opex),
      if (hiringCost > 0) LedgerLine('Recruiting', -hiringCost),
      if (severance > 0) LedgerLine('Severance', -severance),
    ]);

    // 4. Funding closes.
    final hist = [...(s['mrrHistory'] as List).cast<num>(), mrr];
    var closedNote = '';
    var multiple = 0.0;
    if (raiseStart > 0 && s['raised'] != true && round == raiseStart + 2) {
      final n = hist.length;
      final growth = math.pow(hist[n - 1] / hist[n - 4], 1 / 3) - 1;
      multiple = growth >= 0.08 ? 6 : growth >= 0.04 ? 4 : 2.5;
      final pre = mrr * 12 * multiple;
      final dilution = raiseAmount / (pre + raiseAmount);
      s['founderStake'] = d0(s['founderStake']) * (1 - dilution);
      s['raised'] = true;
      cash += raiseAmount;
      ledger.add(LedgerLine('Funding round closed', raiseAmount));
      closedNote = 'Your round closed: ${formatLakh(raiseAmount)} at a '
          '${formatLakh(pre)} pre-money valuation (${_x(multiple)}× annualised '
          'MRR, after ${formatPercent(growth, decimals: 1)} average monthly '
          'growth), diluting existing holders by '
          '${formatPercent(dilution, decimals: 0)}.';
    }
    var bankrupt = false;
    if (cash < 0) {
      bankrupt = true;
      ledger.add(LedgerLine('Emergency founder loan', -cash));
      cash = 0;
    }
    ledger.add(LedgerLine('Closing cash', cash, isTotal: true));

    final grossBurn =
        payroll + commission + marketing + opex + hiringCost + severance;
    final netBurn = grossBurn - mrr;
    final netNewMrr = mrr - prevMrr;
    final burnMultiple = netNewMrr > 0 ? netBurn / netNewMrr : 99.0;
    final runway = netBurn > 0 ? cash / netBurn : 99.0;

    s['cash'] = cash;
    s['customers'] = customers;
    s['price'] = price;
    s['eng'] = eng;
    s['sales'] = salesReps;
    s['lastMrr'] = mrr;
    s['deferred'] = deferred;
    s['mrrHistory'] = hist;

    final metrics = <String, double>{
      'cash': cash,
      'runway': double.parse(math.min(runway, 99).toStringAsFixed(1)),
      'mrr': mrr,
      'mrrGrowth': mrr / prevMrr - 1,
      'burnMultiple':
          double.parse(math.max(0, math.min(burnMultiple, 99)).toStringAsFixed(1)),
      'netBurn': netBurn,
      'customers': customers,
      'churn': churn,
      'headcount': eng + salesReps + 4,
      'founderStake': d0(s['founderStake']),
      'newCustomers': newCust,
    };

    final outcome = <FeedbackItem>[
      FeedbackItem('${formatInt(newCust)} customers joined and '
          '${formatInt(lost)} left; MRR moved from ${formatLakh(prevMrr)} '
          'to ${formatLakh(mrr)} '
          '(${formatSigned((mrr / prevMrr - 1) * 100, (v) => '${v.toStringAsFixed(1)}%')}).'),
      FeedbackItem('Net burn was ${formatLakh(netBurn)}; cash is '
          '${formatLakh(cash)}, '
          '${runway >= 99 ? 'and you are cash-flow positive' : 'about ${runway.toStringAsFixed(1)} months of runway'}.'),
      if (closedNote.isNotEmpty) FeedbackItem(closedNote),
      if (shockLost > 0)
        FeedbackItem('The association\'s exit cost ${formatInt(shockLost)} '
            'customers.'),
      if (bankrupt)
        const FeedbackItem('The company ran out of cash; the founders lent '
            'it money to make payroll. In reality this is often the end.'),
    ];

    final concept = <FeedbackItem>[];
    if (runway < 6 && s['raised'] != true && raiseStart == 0) {
      concept.add(FeedbackItem(
          'Runway is ${runway.toStringAsFixed(1)} months and no round is '
          'under way. Rounds take time; raising with little runway weakens '
          'your negotiating position.',
          conceptId: 'fundraising-dilution'));
    }
    if (burnMultiple > 3 && netNewMrr > 0) {
      concept.add(FeedbackItem(
          'You burned ${formatLakh(netBurn)} to add ${formatLakh(netNewMrr)} '
          'of net new MRR — a burn multiple of '
          '${burnMultiple.toStringAsFixed(1)}. Investors read this as '
          'inefficient growth.',
          conceptId: 'saas-unit-economics'));
    }
    if (hEng < 0) {
      concept.add(const FeedbackItem(
          'Cutting engineers lowers burn now but raises churn later — a '
          'slower, less visible cost.',
          conceptId: 'runway-burn'));
    }
    if (multiple > 0) {
      concept.add(FeedbackItem(
          'Growth set your valuation multiple (${_x(multiple)}×). The same '
          'raise at a lower multiple costs founders a larger stake.',
          conceptId: 'fundraising-dilution'));
    }
    if (concept.isEmpty) {
      concept.add(const FeedbackItem(
          'Runway = cash ÷ net burn. Every hire extends the burn for every '
          'remaining month, so its payback has to fit inside the runway.',
          conceptId: 'runway-burn'));
    }

    final messages = <StakeholderMessage>[];
    if (runway < 4 && s['raised'] != true) {
      messages.add(const StakeholderMessage('Sanjay Iyer', 'Lead angel',
          'Your runway is getting short. What is the plan?',
          subject: 'Runway', urgent: true));
    }
    if (hEng < 0 || hSales < 0) {
      messages.add(const StakeholderMessage('Team', 'All-hands',
          'People are anxious after the departures. Morale is down.',
          subject: 'Team morale'));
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
    final actual = result.metrics['cash']!;
    if (predicted != null) {
      final gap = predicted - actual;
      if (gap > 500000) {
        out.add(const FeedbackItem(
            'Cash came in below your forecast. Did you include recruiting, '
            'commission and the full month of new salaries?',
            conceptId: 'runway-burn'));
      } else if (gap < -500000) {
        out.add(const FeedbackItem(
            'Cash beat your forecast. Was it revenue, lower costs, or '
            'funding you did not count?'));
      }
    }
    final a = assumptions.toLowerCase();
    if (!a.contains('runway') && !a.contains('burn') && !a.contains('cash')) {
      out.add(const FeedbackItem(
          'Your assumptions do not mention cash, burn or runway — the '
          'constraint that decides whether the company survives.',
          conceptId: 'runway-burn'));
    }
    return out;
  }
}
