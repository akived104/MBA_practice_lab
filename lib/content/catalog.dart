/// Learning content: subjects, concepts, scenario information cards,
/// diagnostics and the rubric. Content is kept separate from the engines so
/// faculty-reviewed text can change without touching model rules.
library;

import '../engine/capacity_engine.dart';
import '../engine/pricing_engine.dart';
import '../engine/working_capital_engine.dart';
import 'catalog_more.dart';

class Mcq {
  const Mcq(this.question, this.options, this.correct, this.explanation,
      {this.conceptId = ''});
  final String question;
  final List<String> options;
  final int correct;
  final String explanation;
  final String conceptId;
}

class Concept {
  const Concept({
    required this.id,
    required this.name,
    required this.subjectId,
    required this.topic,
    required this.summary,
    this.prerequisites = const [],
    required this.decisions,
    this.scenarioIds = const [],
    required this.misconceptions,
    required this.sources,
  });
  final String id;
  final String name;
  final String subjectId;
  final String topic;
  final String summary;
  final List<String> prerequisites;
  final List<String> decisions;
  final List<String> scenarioIds;
  final List<String> misconceptions;
  final List<String> sources;
}

class Subject {
  const Subject({
    required this.id,
    required this.name,
    required this.description,
    this.plannedScenario = '',
    this.plannedDecisions = '',
    this.plannedOutcome = '',
  });
  final String id;
  final String name;
  final String description;

  /// Roadmap entries for subjects whose scenario is still in development.
  final String plannedScenario;
  final String plannedDecisions;
  final String plannedOutcome;
}

enum DecisionStyle { quantitative, qualitative, mixed }

class ScenarioInfo {
  const ScenarioInfo({
    required this.id,
    required this.title,
    required this.subjectId,
    required this.topic,
    required this.conceptIds,
    required this.prerequisiteConceptIds,
    required this.role,
    required this.industry,
    required this.context,
    required this.objectives,
    required this.durationLabel,
    required this.durationMinutes,
    required this.structure,
    required this.decisionsSummary,
    required this.deliverable,
    required this.limitations,
    required this.difficulty,
    required this.style,
    required this.readinessCheck,
    required this.misconceptions,
    required this.facultyGuide,
    this.teamMode = false,
  });
  final String id;
  final String title;
  final String subjectId;
  final String topic;
  final List<String> conceptIds;
  final List<String> prerequisiteConceptIds;
  final String role;
  final String industry;
  final String context;
  final List<String> objectives;
  final String durationLabel;
  final int durationMinutes;
  final String structure;
  final String decisionsSummary;
  final String deliverable;
  final String limitations;
  final String difficulty; // Introductory, Intermediate, Advanced
  final DecisionStyle style;
  final List<Mcq> readinessCheck;
  final List<String> misconceptions;
  final String facultyGuide;
  final bool teamMode;
}

const subjects = <Subject>[
  Subject(
      id: 'general-management',
      name: 'General management & ERP',
      description: 'Run a whole company through ERP-style sales, materials, '
          'production and finance screens.'),
  Subject(
      id: 'finance',
      name: 'Finance',
      description: 'Financial accounting, corporate finance and working '
          'capital.'),
  Subject(
      id: 'marketing',
      name: 'Marketing & Pricing',
      description: 'Customer choice, pricing and promotion economics.'),
  Subject(
      id: 'operations',
      name: 'Operations',
      description: 'Capacity, flow, quality and constraints.'),
  // Roadmap subjects: concept pages and scenarios are in development.
  Subject(
      id: 'supply-chain',
      name: 'Supply chain',
      description: 'Inventory, service and variability.',
      plannedScenario: 'Demand Shock',
      plannedDecisions:
          'Choose replenishment and supplier policies under delays.',
      plannedOutcome:
          'Understand inventory, service and variability trade-offs.'),
  Subject(
      id: 'strategy',
      name: 'Strategy',
      description: 'Market choice and resource commitment.',
      plannedScenario: 'Enter or Stay Out?',
      plannedDecisions:
          'Select market, entry approach and resource commitments.',
      plannedOutcome: 'Build and challenge a strategic recommendation.'),
  Subject(
      id: 'ob',
      name: 'Organizational behavior',
      description: 'Teams, conversations and interventions.',
      plannedScenario: 'The High-Performing but Difficult Team',
      plannedDecisions:
          'Choose conversations, escalation and team interventions.',
      plannedOutcome: 'Consider stakeholder perspectives and justify an '
          'intervention (assessed with qualitative rubrics).'),
  Subject(
      id: 'hr',
      name: 'HR',
      description: 'Hiring, compensation and capability.',
      plannedScenario: 'Hiring Under Constraints',
      plannedDecisions:
          'Set hiring priorities, compensation and training allocation.',
      plannedOutcome:
          'Balance budget, capability and fairness considerations.'),
  Subject(
      id: 'analytics',
      name: 'Business analytics',
      description: 'Evidence, experiments and inference.',
      plannedScenario: 'Launch the Experiment',
      plannedDecisions:
          'Select metrics, interpret evidence and decide whether to act.',
      plannedOutcome:
          'Distinguish evidence from overconfident inference.'),
  Subject(
      id: 'negotiation',
      name: 'Negotiation',
      description: 'Interests, alternatives and packages.',
      plannedScenario: 'The Supplier Agreement',
      plannedDecisions:
          'Negotiate price, payment, quality and delivery commitments.',
      plannedOutcome:
          'Identify interests, alternatives and package trade-offs.'),
  Subject(
      id: 'product',
      name: 'Product management',
      description: 'Prioritisation under constraints.',
      plannedScenario: 'The Roadmap Decision',
      plannedDecisions: 'Prioritise features under capacity and commercial '
          'constraints.',
      plannedOutcome:
          'Defend prioritisation using evidence and explicit assumptions.'),
  Subject(
      id: 'project',
      name: 'Project management',
      description: 'Schedule, cost, scope and rework.',
      plannedScenario: 'Deliver Before the Deadline',
      plannedDecisions:
          'Adjust staffing, scope, sequencing and quality controls.',
      plannedOutcome: 'Explain the interaction between schedule, cost and '
          'rework.'),
  Subject(
      id: 'ethics',
      name: 'Business ethics',
      description: 'Accountable responses under pressure.',
      plannedScenario: 'Growth Under Pressure',
      plannedDecisions:
          'Respond to misleading reporting or stakeholder pressure.',
      plannedOutcome:
          'Recognise ethical conflicts and justify an accountable response.'),
  Subject(
      id: 'entrepreneurship',
      name: 'Entrepreneurship',
      description: 'Runway, hiring and growth.',
      plannedScenario: 'Survive the Next Six Months',
      plannedDecisions:
          'Allocate cash across hiring, acquisition, product and runway.',
      plannedOutcome:
          'Connect business assumptions with survival and growth.'),
];

bool subjectAvailable(String subjectId) =>
    scenarios.any((s) => s.subjectId == subjectId);

const _financeReading = [
  'Suggested reading: Brealey, Myers & Allen, Principles of Corporate '
      'Finance — short-term financial planning and working capital.',
  'Replace or extend with your faculty\'s approved course material.',
];
const _pricingReading = [
  'Suggested reading: Nagle & Müller, The Strategy and Tactics of Pricing.',
  'Replace or extend with your faculty\'s approved course material.',
];
const _opsReading = [
  'Suggested reading: Goldratt & Cox, The Goal; Hopp & Spearman, Factory '
      'Physics (Little\'s law).',
  'Replace or extend with your faculty\'s approved course material.',
];

const concepts = <Concept>[
  // Finance → Working capital.
  Concept(
    id: 'working-capital-basics',
    name: 'Working capital basics',
    subjectId: 'finance',
    topic: 'Working capital',
    summary: 'Working capital is the money tied up in running the business '
        'day to day: inventory and receivables, less payables. It must be '
        'financed even though it is not an expense.',
    decisions: ['How much stock to hold', 'What payment terms to accept'],
    misconceptions: [
      'Working capital is the same as cash.',
      'Higher working capital is always a sign of strength.',
    ],
    sources: _financeReading,
  ),
  Concept(
    id: 'profit-vs-cash',
    name: 'Profit is not cash',
    subjectId: 'finance',
    topic: 'Working capital',
    summary: 'Accrual profit records revenue when goods are delivered and '
        'costs when they are used. Cash moves when customers pay and bills '
        'are settled. A profitable business can run out of cash.',
    prerequisites: ['working-capital-basics'],
    decisions: ['Whether a growth plan can be funded', 'When to borrow'],
    scenarioIds: [WorkingCapitalEngine.id],
    misconceptions: [
      'A profitable month always increases the bank balance.',
      'Depreciation and timing differences are accounting tricks that do '
          'not matter to managers.',
    ],
    sources: _financeReading,
  ),
  Concept(
    id: 'receivables-cash-conversion',
    name: 'Receivables and cash conversion',
    subjectId: 'finance',
    topic: 'Working capital',
    summary: 'Credit terms decide how long cash is tied up in receivables. '
        'Longer terms can win sales but stretch the cash conversion cycle '
        'and raise bad-debt risk.',
    prerequisites: ['working-capital-basics'],
    decisions: ['Decide customer credit terms', 'Accept a large order on '
        'long terms'],
    scenarioIds: [WorkingCapitalEngine.id],
    misconceptions: [
      'Extra sales on credit help liquidity immediately.',
      'Bad debts only matter for very long terms.',
    ],
    sources: _financeReading,
  ),
  Concept(
    id: 'inventory-investment',
    name: 'Inventory as an investment',
    subjectId: 'finance',
    topic: 'Working capital',
    summary: 'Stock costs cash before it earns revenue. Producing ahead of '
        'demand protects service but ties up liquidity.',
    prerequisites: ['working-capital-basics'],
    decisions: ['How many units to produce'],
    scenarioIds: [WorkingCapitalEngine.id],
    misconceptions: ['Unsold inventory is "free" because it is an asset.'],
    sources: _financeReading,
  ),
  Concept(
    id: 'liquidity-financing',
    name: 'Liquidity and short-term financing',
    subjectId: 'finance',
    topic: 'Financing',
    summary: 'Short-term facilities bridge timing gaps. Planned borrowing is '
        'cheaper and less risky than emergency funding; headroom is the '
        'margin of safety.',
    prerequisites: ['profit-vs-cash'],
    decisions: ['How much to borrow or repay'],
    scenarioIds: [WorkingCapitalEngine.id],
    misconceptions: ['Borrowing is a sign of failure.',
      'Unused facility is wasted.'],
    sources: _financeReading,
  ),
  Concept(
    id: 'growth-liquidity',
    name: 'Growth consumes cash',
    subjectId: 'finance',
    topic: 'Working capital',
    summary: 'Rapid growth increases receivables and inventory before it '
        'increases collections, so growth must be financed.',
    prerequisites: ['profit-vs-cash', 'receivables-cash-conversion'],
    decisions: ['Accept a large order', 'Set a growth plan'],
    scenarioIds: [WorkingCapitalEngine.id],
    misconceptions: ['More sales always solve cash problems.'],
    sources: _financeReading,
  ),
  Concept(
    id: 'cost-of-trade-credit',
    name: 'Cost of trade credit',
    subjectId: 'finance',
    topic: 'Financing',
    summary: 'An early-payment discount is an implicit interest rate. '
        'A 2% discount for paying one month early is worth roughly 27% a '
        'year — but only if the cash is truly spare.',
    prerequisites: ['liquidity-financing'],
    decisions: ['Whether to take a supplier discount'],
    scenarioIds: [WorkingCapitalEngine.id],
    misconceptions: ['A 2% discount is too small to matter.'],
    sources: _financeReading,
  ),
  // Marketing → Pricing.
  Concept(
    id: 'contribution-margin',
    name: 'Contribution margin',
    subjectId: 'marketing',
    topic: 'Pricing',
    summary: 'Contribution is price minus variable cost. It is what each sale '
        'adds towards fixed costs and profit, and it sets how much extra '
        'volume a price cut must create.',
    decisions: ['Set price and discounts', 'Judge promotion spend'],
    scenarioIds: [PricingEngine.id],
    misconceptions: ['Revenue growth means profit growth.',
      'A 10% discount needs only 10% more volume.'],
    sources: _pricingReading,
  ),
  Concept(
    id: 'price-elasticity',
    name: 'Price elasticity of demand',
    subjectId: 'marketing',
    topic: 'Pricing',
    summary: 'Elasticity measures how strongly volume responds to price. '
        'The profit-maximising price depends on elasticity and unit cost.',
    prerequisites: ['contribution-margin'],
    decisions: ['Adjust list price', 'Respond to competitors'],
    scenarioIds: [PricingEngine.id],
    misconceptions: ['Lower prices always increase profit when demand is '
        'elastic.'],
    sources: _pricingReading,
  ),
  Concept(
    id: 'reference-price',
    name: 'Reference prices and discounting',
    subjectId: 'marketing',
    topic: 'Pricing',
    summary: 'Customers judge prices against what they expect to pay. '
        'Frequent or deep discounts lower that reference and make future '
        'full-price sales harder.',
    prerequisites: ['price-elasticity'],
    decisions: ['Decide discount depth and frequency'],
    scenarioIds: [PricingEngine.id],
    misconceptions: ['A discount only affects the month it runs.'],
    sources: _pricingReading,
  ),
  // Operations → Capacity.
  Concept(
    id: 'bottleneck',
    name: 'Bottlenecks and constraints',
    subjectId: 'operations',
    topic: 'Capacity',
    summary: 'A process can go no faster than its slowest step. Capacity '
        'added elsewhere does not raise output; the constraint can move when '
        'conditions change.',
    decisions: ['Where to invest in capacity', 'Where to use overtime'],
    scenarioIds: [CapacityEngine.id],
    misconceptions: ['Every stage should run at 100% utilisation.',
      'Improving any stage improves output.'],
    sources: _opsReading,
  ),
  Concept(
    id: 'wip-littles-law',
    name: 'WIP and Little\'s law',
    subjectId: 'operations',
    topic: 'Flow',
    summary: 'Average lead time = average WIP ÷ throughput. Releasing more '
        'work than the constraint can process increases WIP and waiting '
        'time without increasing output.',
    prerequisites: ['bottleneck'],
    decisions: ['How much work to release'],
    scenarioIds: [CapacityEngine.id],
    misconceptions: ['Starting more work gets more work finished.'],
    sources: _opsReading,
  ),
  Concept(
    id: 'quality-cost',
    name: 'Cost of quality',
    subjectId: 'operations',
    topic: 'Quality',
    summary: 'Prevention and inspection cost money; failures cost more. '
        'Rework consumes capacity, often at the bottleneck.',
    prerequisites: ['bottleneck'],
    decisions: ['Whether to inspect', 'How much overtime to use'],
    scenarioIds: [CapacityEngine.id],
    misconceptions: ['Inspection is pure overhead.',
      'Overtime is free capacity.'],
    sources: _opsReading,
  ),
  ...moreConcepts,
];

Concept? conceptById(String id) {
  for (final c in concepts) {
    if (c.id == id) return c;
  }
  return null;
}

const scenarios = <ScenarioInfo>[
  ScenarioInfo(
    id: WorkingCapitalEngine.id,
    title: 'Growing Sales, Shrinking Cash',
    subjectId: 'finance',
    topic: 'Working capital',
    conceptIds: [
      'profit-vs-cash',
      'receivables-cash-conversion',
      'inventory-investment',
      'liquidity-financing',
      'growth-liquidity',
      'cost-of-trade-credit',
    ],
    prerequisiteConceptIds: ['working-capital-basics'],
    role: 'Finance manager',
    industry: 'Consumer goods',
    context: 'Aster Consumer Products, a fictional consumer-goods business '
        'selling through distributors.',
    objectives: [
      'Explain why a profitable business can face a cash shortage.',
      'Identify how inventory and receivables affect liquidity.',
      'Evaluate borrowing and growth trade-offs.',
      'Recommend a policy supported by evidence.',
    ],
    durationLabel: '30–45 minutes',
    durationMinutes: 40,
    structure: 'Five simulated months',
    decisionsSummary:
        'Production, credit policy, borrowing, and selected payments',
    deliverable: 'Decision journal and management memo',
    limitations: 'Simplified demand, financing and customer-payment '
        'behaviour. No taxes, depreciation or seasonality. Demand response '
        'to credit terms is a stated assumption, not an estimate.',
    difficulty: 'Introductory',
    style: DecisionStyle.quantitative,
    readinessCheck: [
      Mcq(
        'A company sells goods for ₹10 lakh on 60-day credit this month. '
            'What happens to cash this month?',
        [
          'It rises by ₹10 lakh.',
          'It does not change because of this sale; receivables rise by '
              '₹10 lakh.',
          'It falls by ₹10 lakh.',
        ],
        1,
        'Credit sales create receivables; cash arrives when the customer pays.',
        conceptId: 'working-capital-basics',
      ),
      Mcq(
        'Which of these ties up cash?',
        ['Higher payables', 'Higher inventory', 'Lower receivables'],
        1,
        'Inventory is paid for before it is sold. Higher payables and lower '
            'receivables release cash.',
        conceptId: 'working-capital-basics',
      ),
    ],
    misconceptions: [
      'Profitable months always increase cash.',
      'Longer credit terms are free growth.',
      'Taking every discount is always good financial management.',
    ],
    facultyGuide: 'Run as a 40-minute individual exercise followed by a '
        '20-minute debrief. Useful debrief prompts: compare students who '
        'accepted the large order with those who declined; ask who planned '
        'borrowing before Month 3 versus who relied on the automatic draw; '
        'discuss the implied annual rate of the supplier discount.',
  ),
  ScenarioInfo(
    id: PricingEngine.id,
    title: 'The Price–Volume Dilemma',
    subjectId: 'marketing',
    topic: 'Pricing',
    conceptIds: ['contribution-margin', 'price-elasticity', 'reference-price'],
    prerequisiteConceptIds: ['contribution-margin'],
    role: 'Product marketing manager',
    industry: 'Consumer durables',
    context: 'Ember, a fictional kitchen-appliance brand selling a '
        'mid-range electric kettle through retailers.',
    objectives: [
      'Calculate the volume increase a price cut must create.',
      'Explain how discounting changes reference prices.',
      'Decide when to pass on cost increases.',
      'Recognise when capacity makes discounting unprofitable.',
    ],
    durationLabel: '25–35 minutes',
    durationMinutes: 30,
    structure: 'Four simulated months',
    decisionsSummary: 'List price, temporary discount, promotion intensity',
    deliverable: 'Decision journal and pricing memo',
    limitations: 'Constant-elasticity demand with a simple reference-price '
        'rule. Competitors do not react to your price. No channel margins.',
    difficulty: 'Intermediate',
    style: DecisionStyle.quantitative,
    readinessCheck: [
      Mcq(
        'Price ₹100, variable cost ₹60. What is the contribution per unit?',
        ['₹100', '₹60', '₹40'],
        2,
        'Contribution = price − variable cost = ₹40.',
        conceptId: 'contribution-margin',
      ),
      Mcq(
        'If price falls 10% and volume rises 10%, what happens to revenue?',
        ['It rises', 'It falls slightly', 'It stays exactly the same'],
        1,
        '0.9 × 1.1 = 0.99, so revenue falls by 1% — and contribution falls '
            'by more.',
        conceptId: 'contribution-margin',
      ),
    ],
    misconceptions: [
      'Matching a competitor\'s price cut is always necessary.',
      'Discounts only affect the current month.',
      'More volume is always better.',
    ],
    facultyGuide: 'Works well in pairs. In the debrief, plot students\' '
        'average price against cumulative profit, and discuss the festival '
        'month where capacity binds.',
  ),
  ScenarioInfo(
    id: CapacityEngine.id,
    title: 'The Capacity Bottleneck',
    subjectId: 'operations',
    topic: 'Capacity',
    conceptIds: ['bottleneck', 'wip-littles-law', 'quality-cost'],
    prerequisiteConceptIds: ['bottleneck'],
    role: 'Plant manager',
    industry: 'Furniture manufacturing',
    context: 'Corvex Furniture, a fictional manufacturer assembling '
        'flat-pack desks on a three-stage line.',
    objectives: [
      'Identify the constraint and notice when it moves.',
      'Use Little\'s law to connect WIP and lead time.',
      'Evaluate overtime and inspection as cost–quality trade-offs.',
      'Target improvement spending where it raises throughput.',
    ],
    durationLabel: '30–40 minutes',
    durationMinutes: 35,
    structure: 'Five simulated weeks',
    decisionsSummary:
        'Release quantity, assembly overtime, improvement projects, '
        'inspection',
    deliverable: 'Decision journal and operations memo',
    limitations: 'Deterministic stage capacities, a single product, no '
        'set-up times and a simple defect model.',
    difficulty: 'Intermediate',
    style: DecisionStyle.quantitative,
    readinessCheck: [
      Mcq(
        'A line has stages that can process 50, 30 and 40 units an hour. '
            'What is its maximum output?',
        ['40 per hour', '30 per hour', '120 per hour'],
        1,
        'The slowest stage (30/hour) limits the whole line.',
        conceptId: 'bottleneck',
      ),
      Mcq(
        'WIP is 200 units and throughput is 50 units a day. What is the '
            'average lead time?',
        ['4 days', '250 days', '0.25 days'],
        0,
        'Little\'s law: lead time = WIP ÷ throughput = 4 days.',
        conceptId: 'wip-littles-law',
      ),
    ],
    misconceptions: [
      'High utilisation everywhere is a sign of efficiency.',
      'Starting more work increases output.',
      'Overtime is free capacity.',
    ],
    facultyGuide: 'The finishing breakdown in Week 2 tests whether students '
        'notice the bottleneck move. Ask who added assembly overtime that '
        'week and what it bought them.',
  ),
  ...moreScenarios,
];

ScenarioInfo scenarioById(String id) =>
    scenarios.firstWhere((s) => s.id == id);

/// Short subject diagnostics used during onboarding. They describe current
/// understanding and point to a starting concept; they do not label ability.
const diagnostics = <String, List<Mcq>>{
  'finance': [
    Mcq(
      'A business reports a profit of ₹5 lakh this month but its bank '
          'balance fell. Which is the most likely reason?',
      [
        'The profit figure is wrong.',
        'Cash was tied up in receivables or inventory.',
        'Profit and cash always move together, so this cannot happen.',
      ],
      1,
      'Profit and cash differ because of timing in working capital.',
      conceptId: 'profit-vs-cash',
    ),
    Mcq(
      'Offering customers longer payment terms will usually…',
      [
        'Increase receivables and delay cash.',
        'Reduce receivables.',
        'Have no effect on cash.',
      ],
      0,
      'Longer terms mean customers hold your cash for longer.',
      conceptId: 'receivables-cash-conversion',
    ),
    Mcq(
      'Which of these is part of working capital?',
      ['A new factory', 'Inventory', 'Long-term debt'],
      1,
      'Inventory, receivables and payables make up working capital.',
      conceptId: 'working-capital-basics',
    ),
  ],
  'marketing': [
    Mcq(
      'A product sells at ₹500 with a variable cost of ₹300. A 20% price cut '
          'needs roughly how much more volume to keep contribution the same?',
      ['20%', '100%', '40%'],
      1,
      'Contribution falls from ₹200 to ₹100, so volume must double.',
      conceptId: 'contribution-margin',
    ),
    Mcq(
      'Demand is elastic when…',
      [
        'volume changes proportionally more than price',
        'volume does not respond to price',
        'price and volume rise together',
      ],
      0,
      'Elastic demand: the % change in volume exceeds the % change in price.',
      conceptId: 'price-elasticity',
    ),
    Mcq(
      'Frequent deep discounts are most likely to…',
      [
        'raise the price customers expect to pay',
        'lower the price customers expect to pay',
        'have no lasting effect',
      ],
      1,
      'Discounts shift customers\' reference price downwards.',
      conceptId: 'reference-price',
    ),
  ],
  'operations': [
    Mcq(
      'Adding capacity to a step that is not the bottleneck will…',
      [
        'increase output proportionally',
        'not increase output',
        'always reduce costs',
      ],
      1,
      'Output is limited by the bottleneck.',
      conceptId: 'bottleneck',
    ),
    Mcq(
      'If WIP doubles while throughput stays the same, lead time…',
      ['halves', 'doubles', 'stays the same'],
      1,
      'Little\'s law: lead time = WIP ÷ throughput.',
      conceptId: 'wip-littles-law',
    ),
    Mcq(
      'Rework at the bottleneck mainly…',
      [
        'uses capacity that could have made new units',
        'has no effect on output',
        'increases throughput',
      ],
      0,
      'Every unit reworked at the constraint displaces a new unit.',
      conceptId: 'quality-cost',
    ),
  ],
  ...moreDiagnostics,
};

class RubricDimension {
  const RubricDimension(this.id, this.name, this.weight, this.descriptor);
  final String id;
  final String name;
  final double weight;
  final String descriptor;
}

/// Proposed decision-quality rubric. Weights are a starting design choice
/// to be reviewed by faculty.
const rubric = <RubricDimension>[
  RubricDimension('framing', 'Problem framing', 0.20,
      'States the objective and the constraints that matter.'),
  RubricDimension('evidence', 'Evidence and concept use', 0.25,
      'Uses the data in the evidence room and names the right concepts.'),
  RubricDimension('tradeoffs', 'Alternatives and trade-offs', 0.20,
      'Considers and rejects alternatives for stated reasons.'),
  RubricDimension('risk', 'Risk and uncertainty awareness', 0.15,
      'Identifies what could go wrong and sizes confidence appropriately.'),
  RubricDimension('reflection', 'Reflection and adaptation', 0.20,
      'Learns from results and adjusts assumptions.'),
];

const rubricLevels = {
  1: 'Beginning',
  2: 'Developing',
  3: 'Proficient',
  4: 'Exemplary',
};

const programStages = [
  'First-year MBA',
  'Second-year MBA',
  'Executive programme',
  'Independent learner',
];

const careerInterests = [
  'Finance',
  'Consulting',
  'Marketing',
  'Operations',
  'Product',
  'Entrepreneurship',
  'General management',
];
