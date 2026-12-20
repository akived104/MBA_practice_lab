/// Content for the second wave of scenarios: ERP, corporate finance,
/// launch marketing, supply chain, entrepreneurship, negotiation and
/// organisational behaviour. Merged into the main catalog.
library;

import '../engine/erp_engine.dart';
import '../engine/ev_turnaround_engine.dart';
import '../engine/expansion_engine.dart';
import '../engine/launch_engine.dart';
import '../engine/negotiation_engine.dart';
import '../engine/startup_engine.dart';
import '../engine/supply_chain_engine.dart';
import '../engine/team_engine.dart';
import 'catalog.dart';

const _faculty = 'Replace or extend with your faculty\'s approved course '
    'material.';

const moreConcepts = <Concept>[
  // Strategy (EV turnaround, from the BizSim scope).
  Concept(
    id: 'cross-functional-tradeoffs',
    name: 'Cross-functional trade-offs',
    subjectId: 'strategy',
    topic: 'Integrated strategy',
    summary: 'A decision in one function moves the others: a price cut '
        'changes volume, which changes production, inventory, supply needs '
        'and cash. Good strategy chooses the trade-off on purpose.',
    prerequisites: ['contribution-margin', 'profit-vs-cash'],
    decisions: [
      'Set price, production and purchasing together',
      'Choose where to invest scarce cash',
    ],
    scenarioIds: [EvTurnaroundEngine.id],
    misconceptions: [
      'Each department can optimise its own numbers.',
      'The highest profit always means the best decisions.',
    ],
    sources: [
      'Suggested reading: Porter, "What Is Strategy?", Harvard Business '
          'Review (1996) — fit across activities.',
      _faculty,
    ],
  ),
  Concept(
    id: 'competitive-response',
    name: 'Competitive response',
    subjectId: 'strategy',
    topic: 'Competition',
    summary: 'Rivals react to your moves. Matching a price cut can start a '
        'price war that lowers margins for everyone; differentiating or '
        'changing segment can avoid it.',
    prerequisites: ['price-elasticity'],
    decisions: ['Respond to a rival\'s price cut', 'Choose a target segment'],
    scenarioIds: [EvTurnaroundEngine.id],
    misconceptions: [
      'Competitors will not respond to my price.',
      'Matching the lowest price is the only way to keep share.',
    ],
    sources: [
      'Suggested reading: Rao, Bergen & Davis, "How to Fight a Price War", '
          'Harvard Business Review (2000).',
      _faculty,
    ],
  ),
  // General management & ERP.
  Concept(
    id: 'mrp-bom',
    name: 'Material requirements planning',
    subjectId: 'general-management',
    topic: 'ERP & planning',
    summary: 'MRP explodes a production plan through the bill of materials '
        'into the materials needed and when to order them, given lead times. '
        'The scarcest material sets output.',
    decisions: ['Size purchase orders', 'Decide whether to expedite'],
    scenarioIds: [ErpEngine.id],
    misconceptions: [
      'The production plan is what the plant will make.',
      'Running out of one cheap component only affects one product.',
    ],
    sources: [
      'Suggested reading: Jacobs & Chase, Operations and Supply Chain '
          'Management — MRP and ERP chapters.',
      _faculty,
    ],
  ),
  Concept(
    id: 'sop-planning',
    name: 'Sales and operations planning',
    subjectId: 'general-management',
    topic: 'ERP & planning',
    summary: 'S&OP aligns the demand plan, production, inventory and '
        'finance into one plan, so sales promises, factory output and cash '
        'needs match.',
    prerequisites: ['mrp-bom'],
    decisions: ['Set production against the forecast', 'Accept a bulk order'],
    scenarioIds: [ErpEngine.id],
    misconceptions: [
      'Sales and production can plan separately and reconcile later.',
      'More stock always means better service.',
    ],
    sources: [
      'Suggested reading: Wallace & Stahl, Sales & Operations Planning.',
      _faculty,
    ],
  ),
  Concept(
    id: 'integrated-financials',
    name: 'How operations flow into the financials',
    subjectId: 'general-management',
    topic: 'ERP & planning',
    summary: 'In an integrated system every operational posting moves the '
        'statements: purchases raise inventory and payables, production '
        'moves value into finished goods, sales create revenue, cost of '
        'goods and receivables.',
    prerequisites: ['profit-vs-cash'],
    decisions: ['Plan cash for purchases', 'Read the balance sheet'],
    scenarioIds: [ErpEngine.id],
    misconceptions: ['Inventory purchases are expenses when paid.'],
    sources: [
      'Suggested reading: any introductory financial accounting text — '
          'inventory and cost of goods sold.',
      _faculty,
    ],
  ),
  // Finance → corporate finance.
  Concept(
    id: 'npv-capital-budgeting',
    name: 'NPV and capital budgeting',
    subjectId: 'finance',
    topic: 'Corporate finance',
    summary: 'Net present value discounts a project\'s future cash flows at '
        'the return investors require. Positive NPV creates value; money '
        'already spent (sunk cost) is irrelevant to the next decision.',
    decisions: ['Choose between projects', 'Continue, scale back or abandon'],
    scenarioIds: [ExpansionEngine.id],
    misconceptions: [
      'A project should be finished because so much has been spent on it.',
      'The project with the higher accounting profit is always better.',
    ],
    sources: [
      'Suggested reading: Brealey, Myers & Allen, Principles of Corporate '
          'Finance — NPV and investment decisions.',
      _faculty,
    ],
  ),
  Concept(
    id: 'capital-structure',
    name: 'Capital structure and leverage',
    subjectId: 'finance',
    topic: 'Corporate finance',
    summary: 'Debt is cheaper than equity after tax and raises EPS when '
        'returns exceed its cost, but fixed interest adds financial risk. '
        'Markets price that risk into the multiple they pay.',
    prerequisites: ['npv-capital-budgeting'],
    decisions: ['Choose debt or equity', 'Fixed or floating rate'],
    scenarioIds: [ExpansionEngine.id],
    misconceptions: [
      'Higher EPS always means a higher share price.',
      'Floating-rate debt is cheaper.',
    ],
    sources: [
      'Suggested reading: Berk & DeMarzo, Corporate Finance — capital '
          'structure.',
      _faculty,
    ],
  ),
  Concept(
    id: 'payout-policy',
    name: 'Dividends and buybacks',
    subjectId: 'finance',
    topic: 'Corporate finance',
    summary: 'Returning cash through dividends or buybacks does not create '
        'value by itself; value comes from investing in positive-NPV '
        'projects or avoiding negative-NPV ones.',
    prerequisites: ['npv-capital-budgeting'],
    decisions: ['Set the payout ratio', 'Use surplus cash'],
    scenarioIds: [ExpansionEngine.id],
    misconceptions: ['Buybacks create value because EPS rises.'],
    sources: [
      'Suggested reading: Brealey, Myers & Allen — payout policy.',
      _faculty,
    ],
  ),
  // Marketing → go-to-market.
  Concept(
    id: 'segmentation-targeting',
    name: 'Segmentation and targeting',
    subjectId: 'marketing',
    topic: 'Go-to-market',
    summary: 'Dividing a market into groups with different needs and '
        'responses, then choosing which to serve, focuses scarce budget '
        'where it converts best.',
    decisions: ['Choose a target segment', 'Match channels to segments'],
    scenarioIds: [LaunchEngine.id],
    misconceptions: ['Targeting everyone maximises sales.'],
    sources: [
      'Suggested reading: Kotler & Keller, Marketing Management — STP.',
      _faculty,
    ],
  ),
  Concept(
    id: 'channel-mix',
    name: 'Channel mix and diminishing returns',
    subjectId: 'marketing',
    topic: 'Go-to-market',
    summary: 'Each extra rupee in a channel buys less than the one before. '
        'Allocate the next rupee to the channel with the lowest marginal — '
        'not average — cost per customer.',
    prerequisites: ['segmentation-targeting'],
    decisions: ['Split the budget across channels'],
    scenarioIds: [LaunchEngine.id],
    misconceptions: [
      'Put everything into the channel with the best average CAC.',
    ],
    sources: [
      'Suggested reading: Binet & Field on media effectiveness; marketing-'
          'mix modelling primers.',
      _faculty,
    ],
  ),
  Concept(
    id: 'cac-ltv',
    name: 'CAC and customer lifetime value',
    subjectId: 'marketing',
    topic: 'Go-to-market',
    summary: 'Customer acquisition cost is spend ÷ new customers. Lifetime '
        'value is contribution per period × expected lifetime (≈ 1 ÷ churn). '
        'Growth creates value only when LTV comfortably exceeds CAC.',
    prerequisites: ['contribution-margin'],
    decisions: ['Set price', 'Decide whether to join a discount event'],
    scenarioIds: [LaunchEngine.id, StartupEngine.id],
    misconceptions: ['More customers is always better.',
      'LTV is revenue per customer.'],
    sources: [
      'Suggested reading: Gupta & Lehmann, Managing Customers as '
          'Investments.',
      _faculty,
    ],
  ),
  // Supply chain.
  Concept(
    id: 'lead-time',
    name: 'Lead time and inventory position',
    subjectId: 'supply-chain',
    topic: 'Inventory',
    summary: 'With a lead time, today\'s order serves future demand. Order '
        'decisions should use inventory position (on hand + on order), not '
        'stock on hand alone.',
    decisions: ['How much to order', 'When to expedite'],
    scenarioIds: [SupplyChainEngine.id],
    misconceptions: ['Order when the shelf looks empty.'],
    sources: [
      'Suggested reading: Cachon & Terwiesch, Matching Supply with Demand.',
      _faculty,
    ],
  ),
  Concept(
    id: 'safety-stock',
    name: 'Safety stock and service level',
    subjectId: 'supply-chain',
    topic: 'Inventory',
    summary: 'Safety stock buffers variability in demand and supply over '
        'the lead time. Higher service levels need disproportionately more '
        'stock.',
    prerequisites: ['lead-time'],
    decisions: ['Set the reorder level'],
    scenarioIds: [SupplyChainEngine.id],
    misconceptions: ['Holding lots of stock is the safe choice.'],
    sources: [
      'Suggested reading: Chopra & Meindl, Supply Chain Management — safety '
          'inventory.',
      _faculty,
    ],
  ),
  Concept(
    id: 'bullwhip',
    name: 'The bullwhip effect',
    subjectId: 'supply-chain',
    topic: 'Coordination',
    summary: 'Small swings in customer demand become larger swings in '
        'orders up the chain when each tier reacts to recent orders and '
        'lead times. Sharing data and steady ordering rules dampen it.',
    prerequisites: ['lead-time'],
    decisions: ['Share point-of-sale data', 'Smooth orders'],
    scenarioIds: [SupplyChainEngine.id],
    misconceptions: ['Supplier volatility reflects real demand.'],
    sources: [
      'Suggested reading: Lee, Padmanabhan & Whang, "The Bullwhip Effect in '
          'Supply Chains" (Sloan Management Review, 1997).',
      _faculty,
    ],
  ),
  // Entrepreneurship.
  Concept(
    id: 'runway-burn',
    name: 'Burn rate and runway',
    subjectId: 'entrepreneurship',
    topic: 'Start-up finance',
    summary: 'Net burn is cash out minus cash in each month; runway is cash '
        '÷ net burn. Hiring raises burn for every remaining month.',
    decisions: ['Hire or wait', 'Cut costs'],
    scenarioIds: [StartupEngine.id],
    misconceptions: ['Revenue growth automatically extends runway.'],
    sources: [
      'Suggested reading: Feld & Mendelson, Venture Deals; '
          'founder-written guides on start-up metrics.',
      _faculty,
    ],
  ),
  Concept(
    id: 'saas-unit-economics',
    name: 'Subscription unit economics',
    subjectId: 'entrepreneurship',
    topic: 'Start-up finance',
    summary: 'MRR, churn and the burn multiple (net burn ÷ net new MRR) '
        'show whether growth is efficient. Churn quietly offsets new sales.',
    prerequisites: ['runway-burn'],
    decisions: ['Price', 'Sales versus product hiring'],
    scenarioIds: [StartupEngine.id],
    misconceptions: ['Churn of a few percent a month is harmless.'],
    sources: [
      'Suggested reading: investor essays on SaaS metrics and the burn '
          'multiple.',
      _faculty,
    ],
  ),
  Concept(
    id: 'fundraising-dilution',
    name: 'Fundraising and dilution',
    subjectId: 'entrepreneurship',
    topic: 'Start-up finance',
    summary: 'Valuation depends on growth and leverage at the time you '
        'raise. Raising late, with little runway, costs negotiating power '
        'and ownership.',
    prerequisites: ['runway-burn'],
    decisions: ['When to start a round'],
    scenarioIds: [StartupEngine.id],
    misconceptions: ['Raise only when you need the money.'],
    sources: [
      'Suggested reading: Feld & Mendelson, Venture Deals.',
      _faculty,
    ],
  ),
  // Negotiation.
  Concept(
    id: 'batna-reservation',
    name: 'BATNA and reservation value',
    subjectId: 'negotiation',
    topic: 'Preparation',
    summary: 'Your best alternative to a negotiated agreement sets the '
        'minimum a deal must give you. A credible BATNA is your main source '
        'of power.',
    decisions: ['When to walk away', 'Whether to accept'],
    scenarioIds: [NegotiationEngine.id],
    misconceptions: ['Any deal is better than no deal.',
      'Threats work whether or not they are credible.'],
    sources: [
      'Suggested reading: Fisher, Ury & Patton, Getting to Yes.',
      _faculty,
    ],
  ),
  Concept(
    id: 'integrative-negotiation',
    name: 'Creating value: integrative negotiation',
    subjectId: 'negotiation',
    topic: 'Value creation',
    summary: 'When parties value issues differently, trading across them '
        '(logrolling) creates joint value. Finding the trades needs '
        'questions and information sharing.',
    prerequisites: ['batna-reservation'],
    decisions: ['Package offers across issues', 'Ask and share priorities'],
    scenarioIds: [NegotiationEngine.id],
    misconceptions: ['Negotiation is a fixed pie.',
      'Sharing any information is weakness.'],
    sources: [
      'Suggested reading: Malhotra & Bazerman, Negotiation Genius.',
      _faculty,
    ],
  ),
  Concept(
    id: 'negotiation-relationship',
    name: 'Relationships after the deal',
    subjectId: 'negotiation',
    topic: 'Implementation',
    summary: 'A contract\'s value is realised in implementation. How you '
        'negotiate and manage the deal shapes the counterpart\'s willingness '
        'to perform and to help when things go wrong.',
    prerequisites: ['integrative-negotiation'],
    decisions: ['Enforce, collaborate or reopen terms'],
    scenarioIds: [NegotiationEngine.id],
    misconceptions: ['The negotiation ends at signature.'],
    sources: [
      'Suggested reading: Ertel, "Getting Past Yes" (Harvard Business '
          'Review, 2004).',
      _faculty,
    ],
  ),
  // Organisational behaviour.
  Concept(
    id: 'psych-safety',
    name: 'Psychological safety',
    subjectId: 'ob',
    topic: 'Teams',
    summary: 'A shared belief that the team is safe for interpersonal risk-'
        'taking: asking questions, admitting mistakes, challenging ideas. '
        'Leaders build it by listening, framing work as learning and '
        'responding well to bad news.',
    decisions: ['How to start with a new team', 'How to react to conflict'],
    scenarioIds: [TeamEngine.id],
    misconceptions: ['Psychological safety means being nice or lowering '
        'standards.'],
    sources: [
      'Suggested reading: Edmondson, The Fearless Organization.',
      _faculty,
    ],
  ),
  Concept(
    id: 'feedback-sbi',
    name: 'Giving feedback (SBI)',
    subjectId: 'ob',
    topic: 'Leading people',
    summary: 'Describe the Situation, the specific Behaviour and its Impact. '
        'Private, specific feedback separates behaviour from identity and '
        'invites change.',
    prerequisites: ['psych-safety'],
    decisions: ['Respond to an incident'],
    scenarioIds: [TeamEngine.id],
    misconceptions: ['High performers should be exempt from feedback.'],
    sources: [
      'Suggested reading: Center for Creative Leadership materials on the '
          'SBI model; Stone & Heen, Thanks for the Feedback.',
      _faculty,
    ],
  ),
  Concept(
    id: 'motivation-retention',
    name: 'Motivating and retaining high performers',
    subjectId: 'ob',
    topic: 'Leading people',
    summary: 'Autonomy, mastery and purpose often matter more than pay. '
        'Career paths that recognise expertise without forcing people into '
        'management help retain talent.',
    prerequisites: ['feedback-sbi'],
    decisions: ['Respond to a promotion request', 'Allocate coaching time'],
    scenarioIds: [TeamEngine.id],
    misconceptions: ['The best performer makes the best manager.',
      'A pay rise fixes engagement.'],
    sources: [
      'Suggested reading: Pink, Drive; Hackman, Leading Teams.',
      _faculty,
    ],
  ),
];

const moreScenarios = <ScenarioInfo>[
  ScenarioInfo(
    id: EvTurnaroundEngine.id,
    title: 'Turn Around the EV Maker',
    subjectId: 'strategy',
    topic: 'Integrated strategy',
    conceptIds: [
      'cross-functional-tradeoffs',
      'competitive-response',
      'inventory-investment',
      'safety-stock',
    ],
    prerequisiteConceptIds: ['contribution-margin', 'profit-vs-cash'],
    role: 'CEO',
    industry: 'Electric vehicles',
    context: 'Volta Mobility, a fictional Pune electric-scooter maker, has '
        'slowing sales, a cheaper competitor, rising battery costs, growing '
        'inventory and limited working capital. As CEO you have five '
        'quarters to turn it around.',
    objectives: [
      'Make pricing, marketing, production, supply and capital decisions '
          'that work together.',
      'Respond to a competitor\'s price cut without starting a losing '
          'price war.',
      'Plan batteries and capacity through a supply disruption and a '
          'demand surge.',
      'Protect cash while choosing which opportunity to fund.',
    ],
    durationLabel: '40–60 minutes',
    durationMinutes: 50,
    structure: 'Five simulated quarters',
    decisionsSummary: 'Price, marketing spend, target segment, production, '
        'battery supplier and quantity, capital allocation',
    deliverable: 'Decision journal, board memo and Boardroom Challenge',
    limitations: 'One company, three segments and one rule-based '
        'competitor. Numbers are fictional teaching assumptions, not market '
        'data. Decision quality is scored on illustrative weights (financial '
        '30%, market 20%, operations 20%, strategy 20%, risk 10%).',
    difficulty: 'Advanced',
    style: DecisionStyle.quantitative,
    readinessCheck: [
      Mcq(
        'A scooter sells for ₹1,00,000 and costs ₹80,000 to make. You cut '
            'the price to ₹90,000. By how much must volume rise to keep '
            'total contribution the same?',
        ['10%', '50%', '100%'],
        2,
        'Contribution falls from ₹20,000 to ₹10,000 a scooter, so you must '
            'sell twice as many: +100%.',
        conceptId: 'contribution-margin',
      ),
      Mcq(
        'You build 2,000 more scooters than you sell. What happens to cash?',
        [
          'Nothing until they are sold.',
          'Cash falls by what they cost to make, even though profit does not.',
          'Cash rises because inventory is an asset.',
        ],
        1,
        'Building stock uses cash now; the cost reaches profit only when the '
            'scooters are sold.',
        conceptId: 'profit-vs-cash',
      ),
    ],
    misconceptions: [
      'The highest profit means the best decisions.',
      'Matching a rival\'s price cut is always necessary.',
      'Cheaper suppliers are always better.',
      'Producing at full capacity lowers costs, so it is always right.',
    ],
    facultyGuide: 'Run individually or in teams of five, one person per '
        'function (marketing, operations, supply chain, finance, strategy). '
        'Use standard conditions for comparability; alternative conditions '
        'reshuffle Q2–Q4 events within fixed bounds. Debrief by comparing '
        'decision-quality scores with profit, then run the Boardroom '
        'Challenge.',
    teamMode: true,
  ),
  ScenarioInfo(
    id: ErpEngine.id,
    title: 'Run the Company',
    subjectId: 'general-management',
    topic: 'ERP & planning',
    conceptIds: ['mrp-bom', 'sop-planning', 'integrated-financials'],
    prerequisiteConceptIds: ['profit-vs-cash'],
    role: 'General manager',
    industry: 'Packaged foods',
    context: 'Saffron Trail Foods, a fictional granola-bar maker, run '
        'through ERP-style sales, materials, production and finance screens.',
    objectives: [
      'Connect the sales forecast, production plan and purchase orders.',
      'Use a bill of materials and lead times to avoid shortages.',
      'See how operational choices post to the P&L and balance sheet.',
      'Evaluate a bulk order on margin, capacity and cash together.',
    ],
    durationLabel: '45–60 minutes',
    durationMinutes: 55,
    structure: 'Six simulated months',
    decisionsSummary: 'Prices and marketing (SD), production plan (PP), '
        'purchase orders (MM), credit line (FI)',
    deliverable: 'Decision journal and S&OP memo',
    limitations: 'Two products, one plant, a single market and a simple '
        'demand model. Screens are modelled on ERP concepts and are not a '
        'replica of any vendor\'s software.',
    difficulty: 'Advanced',
    style: DecisionStyle.quantitative,
    readinessCheck: [
      Mcq(
        'A product needs 2 kg of flour per unit. You plan 500 units and have '
            '800 kg of flour. How many units can you make?',
        ['500', '400', '250'],
        1,
        '800 ÷ 2 = 400 units. The material sets the limit.',
        conceptId: 'mrp-bom',
      ),
      Mcq(
        'Raw materials bought on credit are received into stock. What '
            'happens on the balance sheet?',
        [
          'Inventory and payables both rise.',
          'Cash falls and an expense is recorded.',
          'Nothing until they are used.',
        ],
        0,
        'Receiving goods on credit raises inventory and payables; cash moves '
            'when you pay.',
        conceptId: 'integrated-financials',
      ),
    ],
    misconceptions: [
      'The production plan is what the plant will make.',
      'Profit and cash move together.',
      'Accepting every order maximises profit.',
    ],
    facultyGuide: 'Best run in teams of three or four with roles (sales, '
        'operations, procurement, finance) and one shared decision per '
        'month. Debrief by plotting each team\'s service level against '
        'inventory value, and ask which reports they actually used.',
    teamMode: true,
  ),
  ScenarioInfo(
    id: ExpansionEngine.id,
    title: 'Fund the Expansion',
    subjectId: 'finance',
    topic: 'Corporate finance',
    conceptIds: ['npv-capital-budgeting', 'capital-structure',
      'payout-policy'],
    prerequisiteConceptIds: ['npv-capital-budgeting'],
    role: 'Chief financial officer',
    industry: 'Healthcare services',
    context: 'Lumen Diagnostics, a fictional, profitable chain of '
        'diagnostic labs choosing how to grow.',
    objectives: [
      'Choose between projects using NPV, and weigh the risk behind it.',
      'Explain how debt changes EPS, interest cover and valuation.',
      'Ignore sunk costs when a project disappoints.',
      'Judge whether payout choices create value.',
    ],
    durationLabel: '30–40 minutes',
    durationMinutes: 35,
    structure: 'Four simulated years',
    decisionsSummary: 'Project, debt share, rate type, refinancing, '
        'project response, surplus cash, payout ratio',
    deliverable: 'Decision journal and board memo',
    limitations: 'Valuation uses a stated P/E rule instead of a market. No '
        'depreciation or working capital; debt is repaid at the end.',
    difficulty: 'Intermediate',
    style: DecisionStyle.quantitative,
    readinessCheck: [
      Mcq(
        'A project costs ₹100 L today and returns ₹121 L in two years. At '
            '10% a year, what is its NPV?',
        ['₹21 L', 'About zero', '−₹10 L'],
        1,
        '₹121 L ÷ 1.1² = ₹100 L, so NPV ≈ 0.',
        conceptId: 'npv-capital-budgeting',
      ),
      Mcq(
        'Borrowing to fund a project usually…',
        [
          'raises EPS and financial risk if the project earns more than the '
              'cost of debt',
          'lowers risk because interest is tax-deductible',
          'has no effect on shareholders',
        ],
        0,
        'Leverage magnifies returns to shareholders — both up and down.',
        conceptId: 'capital-structure',
      ),
    ],
    misconceptions: [
      'Money already spent is a reason to continue.',
      'Higher EPS always means more value.',
      'Buybacks create value.',
    ],
    facultyGuide: 'Ask students to state their hurdle rate and debt target '
        'before Year 1. In the debrief, compare floating- and fixed-rate '
        'borrowers after the Year 2 rate rise, and discuss who continued, '
        'scaled back or invested more in Year 3.',
  ),
  ScenarioInfo(
    id: LaunchEngine.id,
    title: 'Launch on a Limited Budget',
    subjectId: 'marketing',
    topic: 'Go-to-market',
    conceptIds: ['segmentation-targeting', 'channel-mix', 'cac-ltv'],
    prerequisiteConceptIds: ['contribution-margin'],
    role: 'Growth marketing manager',
    industry: 'Direct-to-consumer beauty',
    context: 'Haldi & Co, a fictional skincare start-up launching a '
        'subscription online with ₹10 L a month.',
    objectives: [
      'Choose a target segment using channel and survey evidence.',
      'Allocate budget at the margin under diminishing returns.',
      'Calculate CAC and LTV and judge growth quality.',
      'Evaluate a discount event on lifetime value, not volume.',
    ],
    durationLabel: '25–35 minutes',
    durationMinutes: 30,
    structure: 'Four simulated months',
    decisionsSummary: 'Target segment, price, budget across four channels, '
        'festival sale',
    deliverable: 'Decision journal and go-to-market memo',
    limitations: 'Stylised channel-response curves and retention; no '
        'creative quality, attribution error or brand effects over time.',
    difficulty: 'Introductory',
    style: DecisionStyle.quantitative,
    readinessCheck: [
      Mcq(
        'You spend ₹2 L and acquire 400 customers. What is the CAC?',
        ['₹200', '₹500', '₹800'],
        1,
        'CAC = ₹2,00,000 ÷ 400 = ₹500.',
        conceptId: 'cac-ltv',
      ),
      Mcq(
        'A channel brought 300 customers for the first ₹1 L and 150 for the '
            'second ₹1 L. What does this show?',
        ['Diminishing returns', 'A tracking error', 'Rising efficiency'],
        0,
        'Each extra rupee bought fewer customers.',
        conceptId: 'channel-mix',
      ),
    ],
    misconceptions: [
      'Target everyone to maximise reach.',
      'The channel with the best average CAC deserves all the budget.',
      'A sale is a cheap way to acquire loyal customers.',
    ],
    facultyGuide: 'Have students declare their segment and a hypothesis '
        'before Month 1. Debrief with a scatter of final LTV ÷ CAC against '
        'subscribers, and discuss the creator gamble in Month 3.',
  ),
  ScenarioInfo(
    id: SupplyChainEngine.id,
    title: 'Demand Shock',
    subjectId: 'supply-chain',
    topic: 'Inventory',
    conceptIds: ['lead-time', 'safety-stock', 'bullwhip'],
    prerequisiteConceptIds: ['lead-time'],
    role: 'Supply planner',
    industry: 'Consumer health distribution',
    context: 'Monsoon Shield, a fictional distributor of mosquito-repellent '
        'refills facing an early monsoon.',
    objectives: [
      'Order on inventory position, allowing for lead times.',
      'Size safety stock against variability.',
      'Use an express supplier only when it prevents lost sales.',
      'Recognise and dampen the bullwhip effect.',
    ],
    durationLabel: '25–35 minutes',
    durationMinutes: 30,
    structure: 'Six simulated weeks',
    decisionsSummary: 'Regular and express orders, data sharing with the '
        'supplier',
    deliverable: 'Decision journal and replenishment policy memo',
    limitations: 'One product, one location, lost sales rather than '
        'backorders, and a simple salvage rule at season end.',
    difficulty: 'Introductory',
    style: DecisionStyle.quantitative,
    readinessCheck: [
      Mcq(
        'You have 200 units on hand and 500 on order arriving next week. '
            'What is your inventory position?',
        ['200', '500', '700'],
        2,
        'Inventory position = on hand + on order.',
        conceptId: 'lead-time',
      ),
      Mcq(
        'Demand is more variable this season. To keep the same service '
            'level you should…',
        ['hold more safety stock', 'hold less safety stock',
          'keep safety stock unchanged'],
        0,
        'More variability needs a bigger buffer.',
        conceptId: 'safety-stock',
      ),
    ],
    misconceptions: [
      'Order when the shelf looks empty.',
      'Chasing last week\'s demand is responsive planning.',
      'Express supply is always worth it in a crisis.',
    ],
    facultyGuide: 'Pairs work well: one plays planner, the other challenges '
        'each order. Plot the class\'s order curves against the demand curve '
        'to show the bullwhip effect.',
  ),
  ScenarioInfo(
    id: StartupEngine.id,
    title: 'Survive the Next Six Months',
    subjectId: 'entrepreneurship',
    topic: 'Start-up finance',
    conceptIds: ['runway-burn', 'saas-unit-economics',
      'fundraising-dilution'],
    prerequisiteConceptIds: ['runway-burn'],
    role: 'Founder-CEO',
    industry: 'Software for small retailers',
    context: 'ShelfWise, a fictional subscription app helping small '
        'retailers manage stock, with ₹40 L in the bank.',
    objectives: [
      'Connect hiring and spending to burn and runway.',
      'Read growth efficiency through churn and the burn multiple.',
      'Time a fundraise and understand what drives valuation.',
      'Make trade-offs between growth and survival explicit.',
    ],
    durationLabel: '30–40 minutes',
    durationMinutes: 35,
    structure: 'Six simulated months',
    decisionsSummary: 'Engineering and sales hiring, marketing, price, '
        'fundraising',
    deliverable: 'Decision journal and investor update',
    limitations: 'One product and market; a stated valuation rule; no '
        'term-sheet terms beyond price.',
    difficulty: 'Intermediate',
    style: DecisionStyle.quantitative,
    readinessCheck: [
      Mcq(
        'A start-up has ₹60 L and burns ₹10 L a month net. What is its '
            'runway?',
        ['10 months', '6 months', '60 months'],
        1,
        'Runway = cash ÷ net burn = 6 months.',
        conceptId: 'runway-burn',
      ),
      Mcq(
        'Net burn ₹12 L produced ₹4 L of net new MRR. The burn multiple is…',
        ['3', '0.33', '16'],
        0,
        'Burn multiple = net burn ÷ net new MRR = 3.',
        conceptId: 'saas-unit-economics',
      ),
    ],
    misconceptions: [
      'Raise only when you need the money.',
      'Revenue growth means the company is safe.',
      'Cutting engineers is a free way to extend runway.',
    ],
    facultyGuide: 'Run with a "board meeting" after Month 3 where teams '
        'present their dashboard. Debrief by comparing the month each team '
        'started fundraising with its runway at the time.',
  ),
  ScenarioInfo(
    id: NegotiationEngine.id,
    title: 'The Supplier Agreement',
    subjectId: 'negotiation',
    topic: 'Multi-issue negotiation',
    conceptIds: ['batna-reservation', 'integrative-negotiation',
      'negotiation-relationship'],
    prerequisiteConceptIds: ['batna-reservation'],
    role: 'Procurement lead',
    industry: 'Food service',
    context: 'Tiffin Trail, a fictional cloud-kitchen chain, negotiating a '
        'packaging contract with EcoPack.',
    objectives: [
      'Prepare with a clear BATNA and priorities.',
      'Create value by trading across issues.',
      'Use questions and information sharing deliberately.',
      'Manage the relationship after the deal.',
    ],
    durationLabel: '20–30 minutes',
    durationMinutes: 25,
    structure: 'Four negotiation sessions',
    decisionsSummary: 'Package offers on price, payment terms, volume and '
        'lead time; negotiating approach; contract management',
    deliverable: 'Decision journal and negotiation debrief',
    limitations: 'A scripted counterpart with fixed preferences; real '
        'counterparts adapt, bluff and have emotions this model does not '
        'capture.',
    difficulty: 'Intermediate',
    style: DecisionStyle.mixed,
    readinessCheck: [
      Mcq(
        'Your BATNA is…',
        [
          'your opening offer',
          'what you will do if no agreement is reached',
          'the other side\'s walk-away price',
        ],
        1,
        'Best Alternative To a Negotiated Agreement.',
        conceptId: 'batna-reservation',
      ),
      Mcq(
        'You care most about delivery speed; the supplier cares most about '
            'fast payment. A value-creating move is to…',
        [
          'split the difference on every issue',
          'offer faster payment in exchange for faster delivery',
          'focus only on price',
        ],
        1,
        'Trade what is cheap for you and valuable to them.',
        conceptId: 'integrative-negotiation',
      ),
    ],
    misconceptions: [
      'Negotiation is a fixed pie.',
      'Revealing any priority weakens you.',
      'The deal ends at signature.',
    ],
    facultyGuide: 'Reveal the supplier\'s scoring sheet only in the debrief. '
        'Plot each student\'s buyer value against joint value; the '
        'top-right corner shows integrative deals.',
  ),
  ScenarioInfo(
    id: TeamEngine.id,
    title: 'The High-Performing but Difficult Team',
    subjectId: 'ob',
    topic: 'Teams',
    conceptIds: ['psych-safety', 'feedback-sbi', 'motivation-retention'],
    prerequisiteConceptIds: ['psych-safety'],
    role: 'New team manager',
    industry: 'Analytics consulting',
    context: 'A five-person analytics team whose star performer delivers '
        'excellent work but undermines junior colleagues.',
    objectives: [
      'Diagnose before intervening.',
      'Give behaviour-based feedback without dismissing results.',
      'Weigh each stakeholder\'s perspective.',
      'Retain high performers without rewarding harmful behaviour.',
    ],
    durationLabel: '20–30 minutes',
    durationMinutes: 25,
    structure: 'Four simulated weeks',
    decisionsSummary: 'Responses to four situations and weekly coaching time',
    deliverable: 'Decision journal and note to your manager '
        '(assessed with the qualitative rubric)',
    limitations: 'People are modelled with four indicators and stated rules '
        'for teaching. Real reactions vary far more; the reasoning in your '
        'journal matters more than the numbers.',
    difficulty: 'Introductory',
    style: DecisionStyle.qualitative,
    readinessCheck: [
      Mcq(
        'Psychological safety in a team means…',
        [
          'people avoid conflict and are always polite',
          'people feel able to speak up, ask questions and admit mistakes',
          'performance standards are relaxed',
        ],
        1,
        'It is about interpersonal risk-taking, not lower standards.',
        conceptId: 'psych-safety',
      ),
      Mcq(
        'Which is SBI-style feedback?',
        [
          '"You\'re too aggressive."',
          '"In Tuesday\'s client call, when you interrupted Divya, she '
              'stopped contributing."',
          '"Everyone thinks you\'re difficult."',
        ],
        1,
        'Situation, behaviour, impact — specific and observable.',
        conceptId: 'feedback-sbi',
      ),
    ],
    misconceptions: [
      'Results excuse behaviour.',
      'The best performer should become the manager.',
      'Addressing conflict publicly sets a clear example.',
    ],
    facultyGuide: 'Use role-play: after Week 2, pairs act out the feedback '
        'conversation. Grade the memo with the rubric; treat the indicator '
        'scores as discussion prompts, not grades.',
  ),
];

const moreDiagnostics = <String, List<Mcq>>{
  'strategy': [
    Mcq(
      'A rival cuts its price 12%. Which response is most likely to protect '
          'profit?',
      [
        'Always match the cut.',
        'Compare the margin you would lose with the volume you would keep, '
            'and consider a segment where price matters less.',
        'Ignore it; customers are loyal.',
      ],
      1,
      'A response should weigh margin against volume and the rival\'s '
          'likely reaction, not reflexively match.',
      conceptId: 'competitive-response',
    ),
    Mcq(
      'Sales want a price cut, operations want full production, finance '
          'wants cash. The CEO should…',
      [
        'side with the largest department',
        'set price, production and purchasing together so they fit',
        'let each function decide its own part',
      ],
      1,
      'Decisions across functions interact; a CEO chooses a coherent set.',
      conceptId: 'cross-functional-tradeoffs',
    ),
  ],
  'general-management': [
    Mcq(
      'An ERP system mainly helps a company…',
      [
        'keep sales, operations and finance working from the same data',
        'replace managers\' decisions',
        'reduce taxes',
      ],
      0,
      'Integration: one transaction updates every module.',
      conceptId: 'integrated-financials',
    ),
    Mcq(
      'A bill of materials lists…',
      ['the components needed per unit', 'supplier invoices',
        'customer orders'],
      0,
      'It drives material requirements planning.',
      conceptId: 'mrp-bom',
    ),
    Mcq(
      'Sales plans a promotion but production is not told. The most likely '
          'result is…',
      ['stock-outs or excess stock', 'higher profit', 'no effect'],
      0,
      'This is why S&OP aligns the plans.',
      conceptId: 'sop-planning',
    ),
  ],
  'supply-chain': [
    Mcq(
      'With a two-week lead time, today\'s order mainly serves…',
      ['today\'s demand', 'demand in two weeks', 'last week\'s demand'],
      1,
      'Orders arrive after the lead time.',
      conceptId: 'lead-time',
    ),
    Mcq(
      'Safety stock protects against…',
      ['variability in demand and supply', 'price increases',
        'theft'],
      0,
      'It buffers uncertainty over the lead time.',
      conceptId: 'safety-stock',
    ),
    Mcq(
      'Orders to a manufacturer swing far more than consumer sales. This '
          'is called…',
      ['the bullwhip effect', 'economies of scale', 'just-in-time'],
      0,
      'Amplification up the supply chain.',
      conceptId: 'bullwhip',
    ),
  ],
  'entrepreneurship': [
    Mcq(
      'Runway is…',
      ['cash ÷ net monthly burn', 'revenue ÷ costs',
        'months since founding'],
      0,
      'How many months the company can operate at current burn.',
      conceptId: 'runway-burn',
    ),
    Mcq(
      'Monthly churn of 5% means a customer stays on average about…',
      ['5 months', '20 months', '95 months'],
      1,
      'Expected lifetime ≈ 1 ÷ churn = 20 months.',
      conceptId: 'saas-unit-economics',
    ),
    Mcq(
      'A start-up that raises money with only two months of runway '
          'usually…',
      ['gets better terms', 'has less negotiating power',
        'is not affected'],
      1,
      'Investors know you need the money.',
      conceptId: 'fundraising-dilution',
    ),
  ],
  'negotiation': [
    Mcq(
      'Your reservation value is…',
      [
        'the worst deal you would still accept',
        'your first offer',
        'the market price',
      ],
      0,
      'It is set by your BATNA.',
      conceptId: 'batna-reservation',
    ),
    Mcq(
      'Logrolling means…',
      [
        'conceding on every issue',
        'trading issues the sides value differently',
        'delaying the negotiation',
      ],
      1,
      'It creates joint value.',
      conceptId: 'integrative-negotiation',
    ),
    Mcq(
      'After a contract is signed, squeezing the supplier for more…',
      [
        'has no downside',
        'can damage performance and goodwill you will need later',
        'is always expected',
      ],
      1,
      'Implementation depends on the relationship.',
      conceptId: 'negotiation-relationship',
    ),
  ],
  'ob': [
    Mcq(
      'Team members stop asking questions after being criticised in '
          'public. This mainly reflects low…',
      ['psychological safety', 'pay', 'workload'],
      0,
      'People avoid interpersonal risk when it feels unsafe.',
      conceptId: 'psych-safety',
    ),
    Mcq(
      'Effective feedback is…',
      [
        'general and about personality',
        'specific about behaviour and its impact',
        'given only at annual reviews',
      ],
      1,
      'Specific, timely and behaviour-based.',
      conceptId: 'feedback-sbi',
    ),
    Mcq(
      'The best individual contributor will…',
      [
        'always be the best manager',
        'not necessarily be the best manager',
        'never be a good manager',
      ],
      1,
      'Management needs different skills; expert career paths help.',
      conceptId: 'motivation-retention',
    ),
  ],
};
