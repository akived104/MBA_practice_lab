import 'dart:math' as math;

import '../core/format.dart';
import '../core/seeded_random.dart';
import 'engine.dart';

/// "Fund the Expansion" — capital budgeting, capital structure and payout.
///
/// The student is CFO of Lumen Diagnostics, a fictional chain of diagnostic
/// labs, for four years: choosing an expansion project, how to finance it,
/// how to respond when rates rise and the project disappoints, and what to
/// do with surplus cash.
///
/// Model (explicit teaching assumptions):
///  * Existing business EBIT ₹120 L, growing 5% a year (±3% seeded).
///  * Tax 25% on EBIT less interest. No depreciation: EBIT ≈ operating cash.
///  * Share price = EPS × P/E. The P/E starts at 12 and moves with growth
///    (+ for a project on track) and risk (− for high leverage or weak
///    interest cover). This is a classroom valuation rule, not a market.
///  * New equity is issued at 95% of the current share price.
class ExpansionEngine extends ScenarioEngine {
  static const id = 'fund-the-expansion';

  static const double taxRate = 0.25;
  static const double startShares = 1000000;
  static const double hurdle = 0.12;

  static const projects = {
    'labs': (
      name: '6 new neighbourhood labs',
      capex: 30000000.0,
      ebit: [3000000.0, 5500000.0, 6000000.0, 6500000.0],
    ),
    'home': (
      name: 'Home-collection & digital reports platform',
      capex: 15000000.0,
      ebit: [1000000.0, 3500000.0, 5500000.0, 7000000.0],
    ),
  };

  @override
  String get scenarioId => id;
  @override
  String get version => '1.0.0';
  @override
  int get roundCount => 4;
  @override
  String get roundUnit => 'Year';
  @override
  String get ledgerTitle => 'Cash reconciliation';
  @override
  String get predictionMetric => 'eps';

  @override
  List<MetricDef> get metrics => const [
        MetricDef('eps', 'Earnings per share', MetricFormat.rupees,
            headline: true),
        MetricDef('sharePrice', 'Share price', MetricFormat.rupees,
            headline: true),
        MetricDef('interestCover', 'Interest cover (×)', MetricFormat.number,
            headline: true,
            description: 'EBIT ÷ interest. Lenders worry below 3×.'),
        MetricDef('leverage', 'Net debt ÷ EBIT (×)', MetricFormat.number,
            headline: true,
            higherIsBetter: false,
            description: 'Above about 2.5× the market applies a risk '
                'discount.'),
        MetricDef('tsr', 'Total shareholder return', MetricFormat.percent,
            headline: true,
            description: 'Share price gain plus dividends since you took '
                'over.'),
        MetricDef('ebit', 'EBIT', MetricFormat.lakh),
        MetricDef('netIncome', 'Net income', MetricFormat.lakh),
        MetricDef('cash', 'Cash', MetricFormat.lakh),
        MetricDef('debt', 'Debt', MetricFormat.lakh, higherIsBetter: false),
        MetricDef('pe', 'P/E multiple', MetricFormat.number),
        MetricDef('dividends', 'Dividends paid', MetricFormat.lakh),
      ];

  @override
  List<String> get assumptions => const [
        'Existing business EBIT ₹120 L a year, growing about 5% a year '
            '(±3%, seeded).',
        'Tax 25% of (EBIT − interest). No depreciation: EBIT is treated as '
            'operating cash flow. Capital spending is paid upfront.',
        'Fixed-rate debt costs 10%. Floating-rate debt costs 8.5% now and '
            'moves with market rates. Debt is repaid at the end, not in '
            'instalments.',
        'New shares are issued at 95% of the current price (10 lakh shares '
            'at the start).',
        'Share price = EPS × P/E. P/E starts at 12; +2 while a growth '
            'project is on track; −1 for every 0.5× of net debt ÷ EBIT above '
            '2.0×; −2 if interest cover is below 3×.',
        'If cash would fall below zero, a bridge loan at 14% covers it.',
        'Projects are appraised at a 12% hurdle rate with 3% growth after '
            'year 4. These are teaching assumptions.',
      ];

  @override
  List<String> get orderOfEvents => const [
        'Your project, financing and cash decisions are executed',
        'The year\'s EBIT is earned (existing business + project)',
        'Interest and tax are paid',
        'Dividends are paid from net income at your payout ratio',
        'Bridge loan drawn if cash is negative',
        'EPS, P/E and share price are calculated',
      ];

  @override
  List<String> get debriefQuestions => const [
        'Was your project choice supported by its NPV, and how did you '
            'weigh the risk the NPV hides?',
        'How did your financing mix change EPS, interest cover and the '
            'share price? Where did leverage help, and where did it hurt?',
        'When the project disappointed, did you treat money already spent '
            'as a reason to continue?',
        'Did your payout and buyback choices create value or only move EPS?',
      ];

  @override
  String get memoPrompt =>
      'Write a board memo (about 300 words) recommending a financing and '
      'payout policy for the next three years. Use the NPV, EPS, interest '
      'cover and leverage evidence from your decisions.';

  @override
  TransferQuestion get transfer => const TransferQuestion(
        situation: 'A company has spent ₹50 L on a product that is behind '
            'schedule. Finishing it needs another ₹30 L; the expected '
            'present value of its future cash flows is now ₹40 L.',
        question: 'What should the company do?',
        options: [
          'Stop: total cost (₹80 L) exceeds the ₹40 L value.',
          'Continue: ₹40 L of value for ₹30 L more is worth it; the ₹50 L '
              'is sunk.',
          'Continue at any cost so the ₹50 L is not wasted.',
          'It cannot be decided without knowing the original budget.',
        ],
        correctIndex: 1,
        explanation: 'Only future cash flows matter. Spending ₹30 L to get '
            '₹40 L adds ₹10 L of value, whatever was spent before.',
        prompt: 'Explain why the ₹50 L is irrelevant, and name one risk '
            'that might still justify stopping.',
      );

  // ----------------------------------------------------------- conditions

  double _rateShock(String c) => c == 'alternative' ? 0.04 : 0.025;
  double _projectShock(String c) => c == 'alternative' ? 0.15 : 0.30;
  int get _shockYear => 3;

  double floatingRate(String c, int year) =>
      year >= 2 ? 0.085 + _rateShock(c) : 0.085;

  /// NPV of a project at [rate], with terminal growth of 3% after year 4.
  double npv(String project, {double rate = hurdle, double shock = 0}) {
    final p = projects[project];
    if (p == null) return 0;
    var v = -p.capex;
    for (var y = 1; y <= 4; y++) {
      final ebit = p.ebit[y - 1] * (y >= _shockYear ? 1 - shock : 1);
      v += ebit * (1 - taxRate) / math.pow(1 + rate, y);
    }
    final last = p.ebit[3] * (1 - shock) * (1 - taxRate);
    v += last * 1.03 / (rate - 0.03) / math.pow(1 + rate, 4);
    return v;
  }

  @override
  SimState initialState(String conditions, int seed) => {
        'year': 0,
        'baseEbit': 12000000.0,
        'project': 'none',
        'projectScale': 1.0,
        'boost': false,
        'debt': 0.0,
        'bridge': 0.0,
        'rateType': 'fixed',
        'fixedRate': 0.10,
        'cash': 8000000.0,
        'shares': startShares,
        'price': 108.0,
        'startPrice': 108.0,
        'cumDps': 0.0,
        'lastEps': 9.0,
      };

  @override
  Map<String, double> openingMetrics(SimState s) => {
        'eps': 9,
        'sharePrice': 108,
        'interestCover': 99,
        'leverage': -8000000 / 12000000,
        'tsr': 0,
        'ebit': 12000000,
        'netIncome': 9000000,
        'cash': 8000000,
        'debt': 0,
        'pe': 12,
        'dividends': 0,
      };

  @override
  List<DecisionSpec> decisionSpecs(SimState s, int round, String conditions) {
    final project = s['project'] as String;
    return [
      if (round == 1) ...[
        DecisionSpec(
          id: 'project',
          group: 'Investment',
          label: 'Expansion project',
          help: 'See the project appraisal in the evidence room.',
          kind: DecisionKind.choice,
          options: [
            const ChoiceOption('none', 'No project', 'Keep cash'),
            ChoiceOption('labs', 'New labs',
                '${formatLakh(projects['labs']!.capex, decimals: 0)} capex'),
            ChoiceOption('home', 'Home platform',
                '${formatLakh(projects['home']!.capex, decimals: 0)} capex'),
          ],
          defaultValue: 'none',
          concept: 'npv-capital-budgeting',
        ),
        const DecisionSpec(
          id: 'debtShare',
          group: 'Financing',
          label: 'Share of capex funded with debt',
          help: 'The rest is funded from cash first, then by issuing new '
              'shares at 95% of the share price.',
          kind: DecisionKind.slider,
          min: 0,
          max: 100,
          step: 10,
          unit: '%',
          defaultValue: 50.0,
          concept: 'capital-structure',
        ),
        const DecisionSpec(
          id: 'useCash',
          group: 'Financing',
          label: 'Cash used towards capex',
          help: 'Existing cash put into the project before issuing shares.',
          kind: DecisionKind.slider,
          min: 0,
          max: 6000000,
          step: 500000,
          format: MetricFormat.lakh,
          defaultValue: 3000000.0,
          concept: 'capital-structure',
        ),
        const DecisionSpec(
          id: 'rateType',
          group: 'Financing',
          label: 'Interest rate on new debt',
          help: 'Floating is cheaper today but moves with market rates.',
          kind: DecisionKind.choice,
          options: [
            ChoiceOption('fixed', 'Fixed', '10% for the term'),
            ChoiceOption('floating', 'Floating', '8.5% now, can change'),
          ],
          defaultValue: 'fixed',
          concept: 'capital-structure',
        ),
      ],
      if (round == 2 && s['rateType'] == 'floating' && d0(s['debt']) > 0)
        const DecisionSpec(
          id: 'refinance',
          group: 'Financing',
          label: 'Refinance floating debt at a fixed rate?',
          help: 'Locks in 11.5% for the remaining years, with a 1% '
              'arrangement fee.',
          kind: DecisionKind.toggle,
          defaultValue: false,
          concept: 'capital-structure',
        ),
      if (round == 3 && project != 'none')
        const DecisionSpec(
          id: 'projectAction',
          group: 'Investment',
          label: 'Response to the project shortfall',
          help: 'Money already spent is gone whatever you choose.',
          kind: DecisionKind.choice,
          options: [
            ChoiceOption('continue', 'Continue', 'Accept lower returns'),
            ChoiceOption('scale', 'Scale back',
                'Sell half for 60% of its cost'),
            ChoiceOption('boost', 'Invest more',
                '₹60 L to recover two-thirds of the gap'),
          ],
          defaultValue: 'continue',
          concept: 'npv-capital-budgeting',
        ),
      if (round == 4) ...[
        const DecisionSpec(
          id: 'surplusUse',
          group: 'Payout',
          label: 'Use of surplus cash',
          help: 'Applies to the amount below.',
          kind: DecisionKind.choice,
          options: [
            ChoiceOption('keep', 'Keep', 'Hold as cash'),
            ChoiceOption('repay', 'Repay debt', 'Cuts interest'),
            ChoiceOption('buyback', 'Buy back shares', 'At today\'s price'),
            ChoiceOption('acquire', 'Acquire lab',
                '₹150 L, adds ₹14 L EBIT'),
          ],
          defaultValue: 'keep',
          concept: 'payout-policy',
        ),
        DecisionSpec(
          id: 'surplusAmount',
          group: 'Payout',
          label: 'Amount',
          help: 'Cash available now: ${formatLakh(d0(s['cash']))}. The '
              'acquisition always costs ₹150 L (bridge loan if short).',
          kind: DecisionKind.slider,
          min: 0,
          max: math.max(0, (d0(s['cash']) / 500000).floor() * 500000.0),
          step: 500000,
          format: MetricFormat.lakh,
          defaultValue: 0.0,
          concept: 'payout-policy',
        ),
      ],
      const DecisionSpec(
        id: 'payout',
        group: 'Payout',
        label: 'Dividend payout ratio',
        help: 'Share of this year\'s net income paid as dividends.',
        kind: DecisionKind.slider,
        min: 0,
        max: 80,
        step: 10,
        unit: '%',
        defaultValue: 30.0,
        concept: 'payout-policy',
      ),
    ];
  }

  @override
  List<ValidationIssue> validate(
      SimState s, Decisions d, int round, String conditions) {
    final out = <ValidationIssue>[];
    if (round == 1) {
      final useCash = numOf(d, 'useCash');
      if (useCash > d0(s['cash'])) {
        out.add(const ValidationIssue(
            Severity.error, 'You cannot use more cash than you hold.',
            field: 'useCash'));
      }
      final p = projects[strOf(d, 'project', 'none')];
      if (p != null) {
        final debt = p.capex * numOf(d, 'debtShare') / 100;
        if (debt / d0(s['baseEbit']) > 2.5) {
          out.add(ValidationIssue(
              Severity.warning,
              'Debt of ${formatLakh(debt)} would be '
              '${(debt / d0(s['baseEbit'])).toStringAsFixed(1)}× EBIT. '
              'Markets discount highly leveraged firms.'));
        }
        if (numOf(d, 'debtShare') == 0 && useCash < p.capex) {
          out.add(ValidationIssue(
              Severity.warning,
              'About ${formatLakh(p.capex - useCash)} of new shares will be '
              'issued, diluting existing shareholders.'));
        }
      }
    }
    if (round == 4) {
      final amt = numOf(d, 'surplusAmount');
      if (amt > d0(s['cash']) + 0.5) {
        out.add(const ValidationIssue(
            Severity.error, 'The amount is more than the cash you hold.',
            field: 'surplusAmount'));
      }
      if (strOf(d, 'surplusUse', 'keep') == 'repay' &&
          amt > d0(s['debt']) + d0(s['bridge']) + 0.5) {
        out.add(const ValidationIssue(
            Severity.error, 'You cannot repay more than you owe.',
            field: 'surplusAmount'));
      }
    }
    final payout = numOf(d, 'payout');
    if (payout < 0 || payout > 80) {
      out.add(const ValidationIssue(
          Severity.error, 'Payout must be between 0% and 80%.',
          field: 'payout'));
    }
    return out;
  }

  // ---------------------------------------------------------------- brief

  @override
  RoundBrief roundBrief(SimState s, int round, String conditions) {
    final project = s['project'] as String;
    final evidence = <EvidenceDoc>[
      EvidenceDoc(
        id: 'position',
        title: 'Financial position',
        type: 'Financial statement',
        body: 'Lumen Diagnostics at the start of year $round.',
        table: [
          ['Item', 'Value'],
          ['Existing business EBIT (last year)', formatLakh(d0(s['baseEbit']))],
          ['Cash', formatLakh(d0(s['cash']))],
          ['Debt', formatLakh(d0(s['debt']) + d0(s['bridge']))],
          ['Rate type', s['rateType'] == 'floating' ? 'Floating' : 'Fixed'],
          ['Shares outstanding', formatInt(d0(s['shares']))],
          ['Share price', formatRupees(d0(s['price']))],
          ['Last EPS', formatRupees(d0(s['lastEps']))],
        ],
      ),
    ];
    if (round == 1) {
      evidence.add(EvidenceDoc(
        id: 'appraisal',
        title: 'Project appraisal',
        type: 'Report',
        body: 'Planned EBIT from each project and NPV at the 12% hurdle '
            'rate, with 3% growth after year 4. Planning team estimates; '
            'the home platform is the less proven model.',
        table: [
          ['Project', 'Capex', 'EBIT Y1', 'Y2', 'Y3', 'Y4', 'NPV @12%'],
          for (final e in projects.entries)
            [
              e.value.name,
              formatLakh(e.value.capex, decimals: 0),
              for (final x in e.value.ebit) formatLakh(x, decimals: 0),
              formatLakh(npv(e.key), decimals: 0),
            ],
        ],
      ));
      evidence.add(const EvidenceDoc(
        id: 'lenders',
        title: 'Lender term sheet',
        type: 'Email',
        body: 'Fixed-rate term loan at 10%, or floating at 8.5% (repo-linked, '
            'resets yearly). We expect interest cover above 3× and net debt '
            'below 2.5× EBIT.',
      ));
    }
    final messages = <StakeholderMessage>[];
    final headlines = <String>[];
    var title = 'Choose and fund the expansion';
    var situation = 'You are CFO of Lumen Diagnostics, a profitable, '
        'debt-free chain of diagnostic labs. The board wants growth and has '
        'two options on the table. Decide whether to invest, how to fund '
        'it, and the dividend payout.';
    var tests = 'NPV-based investment and the EPS–risk trade-off of debt.';
    if (round == 1) {
      messages.add(const StakeholderMessage('Anand Sharma', 'Chairman',
          'Our shareholders like the dividend. Please don\'t dilute them '
          'unless you must.',
          subject: 'Board priorities'));
      messages.add(const StakeholderMessage('Farah Khan', 'Head of strategy',
          'The home platform is where the market is going, but nobody in '
          'our segment has proven the economics yet.',
          subject: 'Project options'));
      headlines.add('Diagnostics sector consolidates as chains expand '
          'beyond metros (simulated).');
    } else if (round == 2) {
      title = 'Interest rates rise';
      situation = 'The central bank has raised policy rates. Floating-rate '
          'loans reset ${(_rateShock(conditions) * 100).toStringAsFixed(1)} '
          'percentage points higher from this year.';
      tests = 'Interest-rate risk and the cost of financial flexibility.';
      headlines.add('Policy rate raised to cool inflation; lenders reprice '
          'floating loans (simulated).');
      if (s['rateType'] == 'floating' && d0(s['debt']) > 0) {
        messages.add(StakeholderMessage('Treasury desk', 'Bank',
            'Your floating rate is now '
            '${(floatingRate(conditions, 2) * 100).toStringAsFixed(1)}%. We '
            'can offer a fixed 11.5% with a 1% fee.',
            subject: 'Rate reset notice',
            urgent: true));
      }
    } else if (round == 3) {
      title = project == 'none'
          ? 'A quiet year'
          : 'The project falls short';
      situation = project == 'none'
          ? 'Competitors who expanded are reporting mixed results. Your '
              'business continues to grow steadily.'
          : 'The ${projects[project]!.name.toLowerCase()} is running about '
              '${(_projectShock(conditions) * 100).round()}% below plan, and '
              'the team now expects that to persist. Decide whether to '
              'continue, scale back or invest more.';
      tests = 'Ignoring sunk costs and valuing the options to scale or '
          'abandon.';
      if (project != 'none') {
        final remaining = npv(project, shock: _projectShock(conditions)) -
            npv(project, shock: 0);
        evidence.add(EvidenceDoc(
          id: 'review',
          title: 'Project review',
          type: 'Report',
          body: 'Updated forecast: EBIT ${(_projectShock(conditions) * 100).round()}% '
              'below plan from this year. The shortfall reduces the '
              'project\'s value by about ${formatLakh(-remaining, decimals: 0)}. '
              'Scaling back recovers 60% of half the capex in cash now; '
              'investing ₹60 L more is expected to recover two-thirds of '
              'the EBIT gap from next year.',
        ));
        messages.add(const StakeholderMessage('Farah Khan', 'Head of strategy',
            'We have already put so much into this. We can\'t stop now.',
            subject: 'Project review'));
      }
    } else {
      title = 'Surplus cash';
      situation = 'The year ahead looks stable and you have built up cash. '
          'A small competing lab is for sale for ₹150 L with EBIT of about '
          '₹14 L. Decide what to do with surplus cash and the payout ratio.';
      tests = 'Payout policy: what creates value versus what only moves EPS.';
      evidence.add(EvidenceDoc(
        id: 'acq',
        title: 'Acquisition summary',
        type: 'Report',
        body: 'Target lab: EBIT about ₹14 L a year, growing 3%. At a 12% '
            'cost of capital its value is about '
            '${formatLakh(1400000 * 0.75 * 1.03 / 0.09, decimals: 0)} '
            'after tax, against a price of ₹150 L.',
      ));
      messages.add(const StakeholderMessage('Investor relations', 'IR',
          'Several shareholders have asked about a buyback. They see it as '
          'a signal of confidence.',
          subject: 'Shareholder feedback'));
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
    final rng = SeededRandom(seed * 13 + round * 6007);
    final openingCash = d0(s['cash']);
    var cash = openingCash;
    var debt = d0(s['debt']);
    var bridge = d0(s['bridge']);
    var shares = d0(s['shares']);
    final price0 = d0(s['price']);
    final ledger = <LedgerLine>[
      LedgerLine('Opening cash', openingCash, isTotal: true)
    ];
    final concept = <FeedbackItem>[];
    final outcome = <FeedbackItem>[];
    var fees = 0.0;

    // 1. Decisions executed.
    if (round == 1) {
      final project = strOf(d, 'project', 'none');
      s['project'] = project;
      final p = projects[project];
      if (p != null) {
        final newDebt = p.capex * numOf(d, 'debtShare') / 100;
        final fromCash =
            math.min(numOf(d, 'useCash'), p.capex - newDebt).clamp(0, cash);
        final equity = p.capex - newDebt - fromCash;
        final issuePrice = price0 * 0.95;
        final newShares = equity > 0 ? equity / issuePrice : 0.0;
        debt += newDebt;
        shares += newShares;
        s['rateType'] = strOf(d, 'rateType', 'fixed');
        ledger.add(LedgerLine('Capital expenditure', -p.capex));
        if (newDebt > 0) ledger.add(LedgerLine('Loan drawn', newDebt));
        if (equity > 0) ledger.add(LedgerLine('New shares issued', equity));
        cash += newDebt + equity - p.capex;
        outcome.add(FeedbackItem('You invested '
            '${formatLakh(p.capex)} in ${p.name.toLowerCase()}: '
            '${formatLakh(newDebt)} debt, ${formatLakh(fromCash.toDouble())} '
            'cash and ${formatLakh(equity)} new equity '
            '(${formatInt(newShares)} shares).'));
        concept.add(FeedbackItem(
            'At the 12% hurdle rate the plan gave this project an NPV of '
            '${formatLakh(npv(project))}. A positive NPV means it is '
            'expected to earn more than investors require.',
            conceptId: 'npv-capital-budgeting'));
      } else {
        outcome.add(const FeedbackItem('You chose not to invest this year.'));
      }
    }
    if (round == 2 && boolOf(d, 'refinance')) {
      fees = debt * 0.01;
      s['rateType'] = 'fixed';
      s['fixedRate'] = 0.115;
      ledger.add(LedgerLine('Refinancing fee', -fees));
      cash -= fees;
    }
    if (round == 3 && s['project'] != 'none') {
      final action = strOf(d, 'projectAction', 'continue');
      final p = projects[s['project']]!;
      if (action == 'scale') {
        final proceeds = p.capex / 2 * 0.6;
        s['projectScale'] = 0.5;
        cash += proceeds;
        ledger.add(LedgerLine('Proceeds from selling half', proceeds));
      } else if (action == 'boost') {
        s['boost'] = true;
        cash -= 6000000;
        ledger.add(const LedgerLine('Additional investment', -6000000));
      }
      s['projectAction'] = action;
    }
    var acquired = false;
    var buybackShares = 0.0;
    if (round == 4) {
      final use = strOf(d, 'surplusUse', 'keep');
      final amt = numOf(d, 'surplusAmount');
      switch (use) {
        case 'repay':
          final fromBridge = math.min(bridge, amt);
          bridge -= fromBridge;
          debt -= amt - fromBridge;
          cash -= amt;
          ledger.add(LedgerLine('Debt repaid', -amt));
        case 'buyback':
          buybackShares = amt / price0;
          shares -= buybackShares;
          cash -= amt;
          ledger.add(LedgerLine('Share buyback', -amt));
        case 'acquire':
          acquired = true;
          s['acquired'] = true;
          cash -= 15000000;
          ledger.add(const LedgerLine('Acquisition of target lab', -15000000));
      }
    }

    // 2. EBIT.
    final growth = 0.05 + rng.range(-0.03, 0.03);
    final baseEbit = d0(s['baseEbit']) * (1 + growth);
    s['baseEbit'] = baseEbit;
    var projectEbit = 0.0;
    final project = s['project'] as String;
    if (project != 'none') {
      final p = projects[project]!;
      var e = p.ebit[round - 1];
      if (round >= _shockYear) {
        var shortfall = _projectShock(conditions);
        if (s['boost'] == true && round > _shockYear) shortfall /= 3;
        e *= 1 - shortfall;
      }
      projectEbit = e * d0(s['projectScale']);
    }
    final acqEbit = (s['acquired'] == true) ? 1400000.0 : 0.0;
    final ebit = baseEbit + projectEbit + acqEbit;

    // 3. Interest and tax.
    final rate = s['rateType'] == 'floating'
        ? floatingRate(conditions, round)
        : d0(s['fixedRate']);
    final interest = debt * rate + bridge * 0.14;
    final tax = math.max(0.0, (ebit - interest) * taxRate);
    final netIncome = ebit - interest - tax;
    final dividends = math.max(0.0, netIncome) * numOf(d, 'payout') / 100;
    cash += ebit - interest - tax - dividends;
    ledger.addAll([
      LedgerLine('Operating cash flow (EBIT)', ebit),
      LedgerLine('Interest', -interest),
      LedgerLine('Tax', -tax),
      LedgerLine('Dividends', -dividends),
    ]);
    if (cash < 0) {
      bridge += -cash;
      ledger.add(LedgerLine('Bridge loan drawn', -cash));
      outcome.add(FeedbackItem('Cash fell short, so a bridge loan of '
          '${formatLakh(-cash)} at 14% was drawn.'));
      cash = 0;
    }
    ledger.add(LedgerLine('Closing cash', cash, isTotal: true));

    // 4. Valuation.
    final eps = netIncome / shares;
    final netDebt = debt + bridge - cash;
    final leverage = netDebt / ebit;
    final cover = interest > 0 ? ebit / interest : 99.0;
    var pe = 12.0;
    final onTrack = project != 'none' &&
        (round < _shockYear ||
            s['boost'] == true ||
            _projectShock(conditions) < 0.2);
    if (onTrack) pe += 2;
    if (leverage > 2.0) pe -= (leverage - 2.0) / 0.5;
    if (cover < 3) pe -= 2;
    if (acquired) pe -= 0.5; // market sceptical of overpaying
    pe = pe.clamp(6.0, 16.0);
    final price = math.max(1.0, eps * pe);
    final dps = dividends / shares;
    final cumDps = d0(s['cumDps']) + dps;
    final tsr = (price + cumDps) / d0(s['startPrice']) - 1;

    s['cash'] = cash;
    s['debt'] = debt;
    s['bridge'] = bridge;
    s['shares'] = shares;
    s['price'] = price;
    s['cumDps'] = cumDps;
    s['lastEps'] = eps;
    s['year'] = round;

    final metrics = <String, double>{
      'eps': eps,
      'sharePrice': price,
      'interestCover': double.parse(math.min(cover, 99).toStringAsFixed(1)),
      'leverage': double.parse(leverage.toStringAsFixed(2)),
      'tsr': tsr,
      'ebit': ebit,
      'netIncome': netIncome,
      'cash': cash,
      'debt': debt + bridge,
      'pe': double.parse(pe.toStringAsFixed(1)),
      'dividends': dividends,
      'projectEbit': projectEbit,
      'interest': interest,
    };

    outcome.addAll([
      FeedbackItem('EBIT was ${formatLakh(ebit)} '
          '(existing business ${formatLakh(baseEbit)}'
          '${projectEbit > 0 ? ', project ${formatLakh(projectEbit)}' : ''}'
          '${acqEbit > 0 ? ', acquired lab ${formatLakh(acqEbit)}' : ''}).'),
      FeedbackItem('After ${formatLakh(interest)} interest and '
          '${formatLakh(tax)} tax, EPS was ${formatRupees(eps)} and the '
          'share price ${formatRupees(price)} at a P/E of '
          '${pe.toStringAsFixed(1)}.'),
    ]);

    if (round == 1 && debt > 0) {
      concept.add(FeedbackItem(
          'Debt raises EPS when the project earns more than the after-tax '
          'cost of debt (${(rate * 0.75 * 100).toStringAsFixed(1)}%), but '
          'it adds fixed interest that must be paid in bad years too.',
          conceptId: 'capital-structure'));
    }
    if (round == 2 && s['rateType'] == 'floating' && debt > 0) {
      concept.add(FeedbackItem(
          'Floating debt now costs ${(rate * 100).toStringAsFixed(1)}%. '
          'The lower starting rate was payment for taking on rate risk.',
          conceptId: 'capital-structure'));
    }
    if (round == 3 && project != 'none') {
      final action = s['projectAction'];
      concept.add(FeedbackItem(
          action == 'continue'
              ? 'You continued. The right test was whether future cash '
                  'flows justify continuing — not what had been spent.'
              : action == 'scale'
                  ? 'Scaling back used the option to abandon part of the '
                      'investment. It is worth it when the cash recovered '
                      'exceeds the value of the cash flows given up.'
                  : 'Investing more is only right if the extra ₹60 L earns '
                      'more than 12% from the recovered EBIT — check the '
                      'numbers, not the sunk cost.',
          conceptId: 'npv-capital-budgeting'));
    }
    if (round == 4) {
      final use = strOf(d, 'surplusUse', 'keep');
      if (use == 'buyback') {
        concept.add(FeedbackItem(
            'The buyback retired ${formatInt(buybackShares)} shares, so EPS '
            'rose. A buyback creates value only if shares are bought below '
            'their worth; otherwise it returns cash, like a dividend.',
            conceptId: 'payout-policy'));
      } else if (use == 'acquire') {
        concept.add(FeedbackItem(
            'The target was worth about '
            '${formatLakh(1400000 * 0.75 * 1.03 / 0.09)} at 12%, against a '
            '₹150 L price: a negative-NPV deal that the market discounts.',
            conceptId: 'npv-capital-budgeting'));
      } else if (use == 'repay') {
        concept.add(const FeedbackItem(
            'Repaying debt cut future interest and risk. With few '
            'positive-NPV uses for the cash, returning it is often right.',
            conceptId: 'payout-policy'));
      }
    }
    if (leverage > 2.5 || cover < 3) {
      concept.add(FeedbackItem(
          'Net debt is ${leverage.toStringAsFixed(1)}× EBIT and interest '
          'cover ${cover.toStringAsFixed(1)}×. The market applied a risk '
          'discount to the P/E.',
          conceptId: 'capital-structure'));
    }
    if (concept.isEmpty) {
      concept.add(const FeedbackItem(
          'Share price reflects both earnings (EPS) and the multiple '
          'investors pay for them, which depends on growth and risk.',
          conceptId: 'capital-structure'));
    }

    final messages = <StakeholderMessage>[];
    if (cover < 3) {
      messages.add(const StakeholderMessage('Credit analyst', 'Rating agency',
          'Interest cover below 3× puts your rating on watch.',
          subject: 'Rating watch', urgent: true));
    }
    if (dividends < d0(before['lastEps']) * shares * 0.15 && round > 1) {
      messages.add(const StakeholderMessage('Anand Sharma', 'Chairman',
          'Some long-standing shareholders have asked why the dividend was '
          'cut.',
          subject: 'Dividend'));
    }
    if (price > price0 * 1.1) {
      messages.add(const StakeholderMessage('Investor relations', 'IR',
          'Analysts upgraded the stock after the results.',
          subject: 'Analyst notes'));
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
    final actual = result.metrics['eps']!;
    if (predicted != null && actual.abs() > 0.01) {
      final gap = (predicted - actual) / actual.abs();
      if (gap > 0.15) {
        out.add(FeedbackItem(
            result.metrics['interest']! > 0
                ? 'Your EPS forecast was high. Did you allow for interest, '
                    'tax and any new shares issued?'
                : 'Your EPS forecast was high. Check the project EBIT you '
                    'assumed against the appraisal.',
            conceptId: 'capital-structure'));
      } else if (gap < -0.15) {
        out.add(const FeedbackItem(
            'EPS beat your forecast. Was that the business, or fewer shares '
            'and more leverage?'));
      }
    }
    final a = assumptions.toLowerCase();
    if (!a.contains('risk') && !a.contains('rate') && !a.contains('debt')) {
      out.add(const FeedbackItem(
          'Your assumptions do not mention risk, rates or debt. A financing '
          'decision is mostly a decision about risk.',
          conceptId: 'capital-structure'));
    }
    return out;
  }
}
