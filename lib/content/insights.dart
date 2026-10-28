/// Insights: short, curated posts per domain — the tools practitioners use
/// and the themes interviewers expect candidates to follow.
///
/// Posts are editorial content written from public information up to early
/// 2026. They are a starting point: each domain also has a live headlines
/// feed, and figures should be checked against a primary source before they
/// are quoted in an interview.
library;

class InsightDomain {
  const InsightDomain({
    required this.id,
    required this.name,
    required this.newsQuery,
    this.subjectIds = const [],
  });
  final String id;
  final String name;

  /// Search terms for the live headlines feed.
  final String newsQuery;

  /// Catalog subjects whose concept primers belong to this domain.
  final List<String> subjectIds;
}

class ToolEntry {
  const ToolEntry(this.name, this.use);
  final String name;
  final String use;
}

enum InsightKind { tools, brief }

class InsightPost {
  const InsightPost({
    required this.id,
    required this.domainId,
    required this.kind,
    required this.title,
    required this.dek,
    required this.minutes,
    required this.intro,
    this.tools = const [],
    this.points = const [],
    this.questions = const [],
    this.follow = const [],
  });
  final String id;
  final String domainId;
  final InsightKind kind;
  final String title;

  /// One-line summary shown in lists.
  final String dek;
  final int minutes;
  final String intro;
  final List<ToolEntry> tools;

  /// Themes or talking points, each one crisp sentence or two.
  final List<String> points;

  /// Interview questions to prepare for.
  final List<String> questions;

  /// Where to follow the topic.
  final List<String> follow;
}

const insightsAsOf = 'early 2026';

const insightsNotice = 'Written from public information up to '
    '$insightsAsOf. Use the live headlines for what happened this week, and '
    'check figures against a primary source before quoting them.';

const insightDomains = <InsightDomain>[
  InsightDomain(
      id: 'finance',
      name: 'Finance',
      newsQuery: 'RBI OR SEBI OR "corporate finance" India',
      subjectIds: ['finance']),
  InsightDomain(
      id: 'marketing',
      name: 'Marketing',
      newsQuery: 'marketing India brands "quick commerce" OR D2C OR FMCG',
      subjectIds: ['marketing']),
  InsightDomain(
      id: 'operations',
      name: 'Operations',
      newsQuery: 'manufacturing India operations PLI OR factory OR '
          'semiconductor',
      subjectIds: ['operations']),
  InsightDomain(
      id: 'supply-chain',
      name: 'Supply chain',
      newsQuery: '"supply chain" OR logistics India tariffs OR shipping',
      subjectIds: ['supply-chain']),
  InsightDomain(
      id: 'strategy',
      name: 'Strategy & consulting',
      newsQuery: 'India merger OR acquisition OR "business strategy" OR '
          'consulting',
      subjectIds: ['strategy']),
  InsightDomain(
      id: 'people',
      name: 'People, HR & leadership',
      newsQuery: 'India HR jobs hiring "labour codes" OR layoffs OR GCC',
      subjectIds: ['ob', 'hr', 'negotiation']),
  InsightDomain(
      id: 'analytics',
      name: 'Analytics & AI',
      newsQuery: '"generative AI" OR "AI agents" enterprise India',
      subjectIds: ['analytics']),
  InsightDomain(
      id: 'product',
      name: 'Product management',
      newsQuery: '"product management" OR "product launch" India tech',
      subjectIds: ['product', 'project']),
  InsightDomain(
      id: 'startups',
      name: 'Start-ups & venture capital',
      newsQuery: 'India startup funding OR IPO OR "venture capital"',
      subjectIds: ['entrepreneurship']),
  InsightDomain(
      id: 'erp',
      name: 'ERP & digital operations',
      newsQuery: 'ERP OR "SAP S/4HANA" OR "digital transformation" India',
      subjectIds: ['general-management']),
];

InsightDomain? insightDomainById(String id) {
  for (final d in insightDomains) {
    if (d.id == id) return d;
  }
  return null;
}

const insightPosts = <InsightPost>[
  // ------------------------------------------------------------- Finance
  InsightPost(
    id: 'finance-tools',
    domainId: 'finance',
    kind: InsightKind.tools,
    title: 'The finance toolkit: what analysts actually open every day',
    dek: 'Spreadsheets still rule, but data terminals, BI and Python sit '
        'alongside them.',
    minutes: 4,
    intro: 'Most finance roles — investment banking, corporate FP&A, equity '
        'research, treasury — share a core toolkit. Knowing what each tool '
        'is for, and being fluent in Excel, matters more than knowing every '
        'menu.',
    tools: [
      ToolEntry('Excel (with Power Query, and Python in Excel)',
          'Models, valuation, scenario analysis. Still the lingua franca.'),
      ToolEntry('Bloomberg Terminal / LSEG Workspace',
          'Market data, news, bond and FX pricing, company financials.'),
      ToolEntry('S&P Capital IQ, FactSet, PitchBook',
          'Comparable companies, transactions, private-market data.'),
      ToolEntry('CMIE Prowess, Capitaline, exchange filings',
          'Indian company financials and disclosures.'),
      ToolEntry('Screener.in, Tijori and similar',
          'Quick screens of listed Indian companies (verify with filings).'),
      ToolEntry('Power BI / Tableau', 'Management dashboards and reporting.'),
      ToolEntry('Anaplan, Oracle EPM, Workday Adaptive Planning',
          'Budgeting, forecasting and FP&A planning cycles.'),
      ToolEntry('SAP S/4HANA Finance, Oracle, BlackLine',
          'General ledger, close and reconciliation in large companies.'),
      ToolEntry('Python (pandas) and SQL',
          'Larger data sets, automation and quantitative analysis.'),
      ToolEntry('AI assistants (Copilot in Excel and general chat tools)',
          'Drafting, summarising filings, formula help — always check the '
              'numbers.'),
    ],
    points: [
      'Interviewers care that you can build a three-statement model and '
          'explain every link — the tool is secondary.',
      'Shortcut fluency in Excel and clean model structure (inputs, '
          'calculations, outputs) are visible signals of experience.',
      'AI tools speed up first drafts, but analysts are accountable for '
          'every number; expect questions on how you verify output.',
    ],
    questions: [
      'Walk me through how a ₹10 change in depreciation flows through the '
          'three statements.',
      'Which data source would you use to build a comparable-company '
          'analysis for an Indian mid-cap, and why?',
    ],
    follow: ['Company annual reports and investor presentations',
      'Exchange filings (NSE, BSE)', 'RBI and SEBI press releases'],
  ),
  InsightPost(
    id: 'finance-brief',
    domainId: 'finance',
    kind: InsightKind.brief,
    title: 'Finance interview brief: themes to know',
    dek: 'Rates, capital markets, regulation and the AI investment cycle.',
    minutes: 5,
    intro: 'Finance interviews often open with "What is happening in the '
        'markets?" A crisp answer names a theme, explains why it matters, '
        'and gives your view. These are the themes that dominated through '
        '$insightsAsOf — confirm the latest numbers before you use them.',
    points: [
      'Interest-rate cycle: after the 2022–23 tightening, major central '
          'banks moved to cutting rates, and the RBI eased policy through '
          '2025. Know the current repo rate, the latest inflation print and '
          'what the RBI\'s stance means for bank margins and borrowing costs.',
      'Equity capital markets: India saw record IPO fundraising in 2024 and '
          'a busy 2025, including large consumer-tech listings. Be ready to '
          'discuss valuation discipline and why companies list in India '
          'rather than abroad.',
      'Retail participation and regulation: SEBI tightened rules on equity '
          'derivatives after its own study found most individual F&O '
          'traders lose money. A good answer links investor protection to '
          'market depth.',
      'Tax and consumption: India rationalised GST rates in 2025 into '
          'fewer slabs. Think through which sectors benefit and how lower '
          'prices pass through to demand.',
      'Trade and tariffs: higher US tariffs in 2025 affected Indian '
          'exporters in several sectors. Expect questions on currency, '
          'export competitiveness and supply-chain shifts.',
      'The AI investment cycle: very large spending on data centres and '
          'chips has driven markets; interviewers may ask whether returns '
          'will justify the capex.',
      'Private credit and alternative assets have grown fast globally — '
          'understand why lenders outside banks are filling financing gaps.',
    ],
    questions: [
      'If the RBI cuts rates by 25 basis points, who benefits and who '
          'loses?',
      'Pitch me a stock or a sector in two minutes.',
      'Would you rather fund a mature company\'s expansion with debt or '
          'equity right now? Why?',
    ],
    follow: ['RBI monetary policy statements', 'SEBI circulars',
      'Union Budget documents', 'Business newspapers\' markets pages'],
  ),
  // ----------------------------------------------------------- Marketing
  InsightPost(
    id: 'marketing-tools',
    domainId: 'marketing',
    kind: InsightKind.tools,
    title: 'The marketer\'s stack in 2026',
    dek: 'From ad platforms to engagement tools and marketing-mix models.',
    minutes: 4,
    intro: 'Brand and growth marketers work across a stack that buys '
        'attention, measures it and keeps customers engaged. You need to '
        'know what each layer does and what its data can and cannot prove.',
    tools: [
      ToolEntry('Google Ads (including Performance Max)',
          'Search, YouTube and automated cross-channel campaigns.'),
      ToolEntry('Meta Ads Manager (Advantage+)',
          'Instagram and Facebook campaigns, increasingly automated.'),
      ToolEntry('Retail media (Amazon, Flipkart, quick-commerce apps)',
          'Ads at the point of purchase, with closed-loop sales data.'),
      ToolEntry('Google Analytics 4 and Tag Manager',
          'Web and app measurement, event tracking.'),
      ToolEntry('CleverTap, MoEngage, WebEngage',
          'Customer engagement: push, in-app and lifecycle campaigns.'),
      ToolEntry('HubSpot, Salesforce Marketing Cloud', 'CRM and B2B marketing '
          'automation.'),
      ToolEntry('Mixpanel, Amplitude', 'Product and funnel analytics.'),
      ToolEntry('Open-source marketing-mix models (Meta Robyn, Google '
          'Meridian)',
          'Estimating channel contribution without user-level tracking.'),
      ToolEntry('Semrush, Ahrefs', 'Search and content research.'),
      ToolEntry('Canva and generative AI tools',
          'Fast creative production and variant testing.'),
    ],
    points: [
      'Platforms increasingly automate targeting and bidding; the '
          'marketer\'s edge shifts to creative, offers and measurement.',
      'Attribution dashboards over-credit the last click. Incrementality '
          'tests and marketing-mix models are how experienced teams decide '
          'budgets.',
    ],
    questions: [
      'How would you know whether a campaign actually caused the sales '
          'increase?',
      'Allocate a ₹50 L launch budget across channels for a new snack brand '
          'and defend it.',
    ],
    follow: ['Brand and agency trade press', 'ASCI guidelines',
      'Platform product announcements'],
  ),
  InsightPost(
    id: 'marketing-brief',
    domainId: 'marketing',
    kind: InsightKind.brief,
    title: 'Marketing interview brief: themes to know',
    dek: 'Quick commerce, retail media, creators, privacy and AI search.',
    minutes: 5,
    intro: 'Marketing interviewers want to see that you follow how '
        'consumers and channels are changing — and that you can turn a '
        'trend into an implication for a brand.',
    points: [
      'Quick commerce (Blinkit, Swiggy Instamart, Zepto and others) has '
          'become a major channel for FMCG and D2C brands in large cities, '
          'changing assortment, pack sizes and trade spend.',
      'Retail media is one of the fastest-growing ad formats: marketplaces '
          'and delivery apps sell ads next to the "buy" button, with sales '
          'data attached.',
      'Creators and influencers are mainstream media; ASCI\'s disclosure '
          'guidelines mean paid partnerships must be labelled.',
      'Privacy and first-party data: India\'s Digital Personal Data '
          'Protection Act and its rules raise the bar on consent. Google '
          'kept third-party cookies in Chrome, but first-party data and '
          'consented measurement still matter.',
      'AI-generated answers in search reduce clicks to websites for some '
          'queries; brands are rethinking content for AI assistants '
          '("generative engine optimisation").',
      'Premiumisation versus value: urban premium segments have grown '
          'while mass-market demand has been uneven — know examples in a '
          'category you like.',
    ],
    questions: [
      'What should a heritage FMCG brand do about quick commerce?',
      'Pick a recent campaign you admired and tell me why it worked.',
      'How would you measure brand-building spend?',
    ],
    follow: ['Company earnings calls (FMCG, retail)', 'ASCI reports',
      'Trade press on media and advertising'],
  ),
  // ---------------------------------------------------------- Operations
  InsightPost(
    id: 'operations-tools',
    domainId: 'operations',
    kind: InsightKind.tools,
    title: 'Operations tools: from the shop floor to the data model',
    dek: 'Lean methods, process mining, simulation and optimisation.',
    minutes: 4,
    intro: 'Operations roles combine improvement methods with data tools. '
        'Interviewers look for structured problem solving first, tools '
        'second.',
    tools: [
      ToolEntry('Lean and Six Sigma (Minitab, JMP)',
          'Process improvement, statistical process control.'),
      ToolEntry('Process mining (Celonis, SAP Signavio)',
          'Reconstructing real process flows from system logs.'),
      ToolEntry('Simulation (AnyLogic, Simio, Arena)',
          'Testing capacity and layout changes before spending money.'),
      ToolEntry('Optimisation (Excel Solver, Python with OR-Tools or '
          'Gurobi)', 'Scheduling, routing and capacity planning.'),
      ToolEntry('MES and IoT platforms (e.g. Siemens, Rockwell)',
          'Real-time production tracking and digital twins.'),
      ToolEntry('ERP production modules (SAP PP/QM, Oracle)',
          'Planning, quality records and costing.'),
      ToolEntry('Power BI / Tableau', 'Operations dashboards — OEE, yield, '
          'on-time delivery.'),
    ],
    points: [
      'Know the core metrics: OEE, throughput, cycle time, lead time, '
          'utilisation, first-pass yield and cost of poor quality.',
      'Little\'s law and bottleneck thinking explain most operations case '
          'questions.',
    ],
    questions: [
      'A plant\'s output is flat despite new machines. How would you '
          'diagnose it?',
      'How would you cut delivery time for an e-commerce warehouse by 30%?',
    ],
    follow: ['Manufacturing and industry trade press',
      'Company plant announcements and earnings calls'],
  ),
  InsightPost(
    id: 'operations-brief',
    domainId: 'operations',
    kind: InsightKind.brief,
    title: 'Operations interview brief: themes to know',
    dek: 'Manufacturing in India, automation, dark stores and energy.',
    minutes: 4,
    intro: 'Operations interviewers often ask how macro trends change '
        'plants, warehouses and service operations.',
    points: [
      'Manufacturing shift: "China plus one" sourcing and production-linked '
          'incentive (PLI) schemes have expanded Indian manufacturing, '
          'notably smartphones and electronics assembly for export.',
      'Semiconductors: India has approved several chip fabrication and '
          'assembly-and-test projects; the first are moving from '
          'construction towards production.',
      'Automation and AI on the shop floor: vision-based quality '
          'inspection, predictive maintenance and digital twins are moving '
          'from pilots to scale.',
      'Dark stores: quick commerce runs hundreds of small urban '
          'warehouses where picking speed, slotting and stock accuracy '
          'decide the 10-minute promise.',
      'Energy and sustainability: rising renewable share, carbon '
          'disclosure (BRSR in India) and customer requirements push '
          'operations to measure emissions.',
    ],
    questions: [
      'What would it take for India to become a global hub for a product '
          'category of your choice?',
      'How would you design operations for a 10-minute delivery promise?',
    ],
    follow: ['Ministry and PLI scheme announcements',
      'Company capex announcements', 'Industry body reports'],
  ),
  // -------------------------------------------------------- Supply chain
  InsightPost(
    id: 'supply-chain-tools',
    domainId: 'supply-chain',
    kind: InsightKind.tools,
    title: 'Supply-chain planning and visibility tools',
    dek: 'Planning suites, visibility platforms and warehouse systems.',
    minutes: 4,
    intro: 'Supply-chain teams plan demand and supply, buy, store and move '
        'goods. Each step has specialist software, often connected to the '
        'ERP.',
    tools: [
      ToolEntry('SAP IBP, Kinaxis, o9 Solutions, Blue Yonder',
          'Demand planning, supply planning and S&OP.'),
      ToolEntry('Coupa, SAP Ariba', 'Procurement and supplier management.'),
      ToolEntry('Manhattan, Blue Yonder WMS, SAP EWM',
          'Warehouse management.'),
      ToolEntry('FourKites, project44', 'Real-time shipment visibility.'),
      ToolEntry('Transport management and route optimisation tools',
          'Load planning and last-mile routing.'),
      ToolEntry('Excel, Python, Power BI',
          'Forecast analysis, inventory policies and dashboards.'),
    ],
    points: [
      'Planners are judged on forecast accuracy, service level (fill rate) '
          'and inventory days — know how they trade off.',
      'Visibility tools show where goods are; planning tools decide what to '
          'do about it. Interviewers like candidates who know the '
          'difference.',
    ],
    questions: [
      'How would you set safety stock for a product with volatile demand '
          'and an unreliable supplier?',
      'What causes the bullwhip effect, and how do you reduce it?',
    ],
    follow: ['Logistics trade press', 'Port and freight-rate reports',
      'Government logistics policy updates'],
  ),
  InsightPost(
    id: 'supply-chain-brief',
    domainId: 'supply-chain',
    kind: InsightKind.brief,
    title: 'Supply-chain interview brief: themes to know',
    dek: 'Tariffs, shipping disruption, critical minerals and logistics '
        'costs.',
    minutes: 5,
    intro: 'Supply chains have been in the headlines since the pandemic. '
        'Interviewers expect you to connect global events to inventory, '
        'sourcing and cost decisions.',
    points: [
      'Trade policy: tariff changes in 2025, especially by the US, pushed '
          'companies to re-examine where they source and assemble — '
          '"friend-shoring" and diversification over pure cost.',
      'Shipping disruption: attacks in the Red Sea from late 2023 forced '
          'many vessels around the Cape of Good Hope, lengthening transit '
          'times and raising freight costs for Asia–Europe trade.',
      'Critical minerals: export controls on rare-earth materials affected '
          'automotive and electronics supply chains, highlighting '
          'single-source risk.',
      'India\'s logistics push: the National Logistics Policy and PM Gati '
          'Shakti aim to lower logistics costs through multimodal '
          'infrastructure and dedicated freight corridors.',
      'Resilience versus efficiency: firms are holding more buffer stock '
          'and dual-sourcing critical parts, accepting some extra cost for '
          'lower risk.',
    ],
    questions: [
      'Your sole supplier of a key component is in a country facing new '
          'tariffs. What do you do in the next 30, 90 and 365 days?',
      'Is just-in-time dead?',
    ],
    follow: ['Freight-rate indices', 'Commerce ministry updates',
      'Company commentary on input costs'],
  ),
  // ------------------------------------------------------------ Strategy
  InsightPost(
    id: 'strategy-tools',
    domainId: 'strategy',
    kind: InsightKind.tools,
    title: 'The strategy and consulting toolkit',
    dek: 'Frameworks, market data and the slide factory — now with AI.',
    minutes: 4,
    intro: 'Consulting and strategy roles rely on structured thinking, '
        'credible data and clear communication. The tools support those '
        'three things.',
    tools: [
      ToolEntry('Frameworks (issue trees, Porter\'s five forces, value chain, '
          '3Cs)', 'Structuring problems — use them as checklists, not '
          'answers.'),
      ToolEntry('PowerPoint with think-cell', 'Charts and storylines.'),
      ToolEntry('Excel', 'Market sizing, business cases, scenario models.'),
      ToolEntry('Statista, Euromonitor, Gartner, CMIE, industry reports',
          'Market data and benchmarks.'),
      ToolEntry('Expert networks and primary interviews',
          'Ground truth where reports run out.'),
      ToolEntry('AI research assistants (including firms\' in-house tools)',
          'Synthesising documents and first drafts of analysis.'),
    ],
    points: [
      'Cases test structure, numeracy and judgement. Practise market sizing '
          'out loud with round numbers.',
      'Lead with the answer, then the support (the pyramid principle).',
    ],
    questions: [
      'Estimate the annual market for school uniforms in India.',
      'Should a large Indian retailer enter quick commerce?',
    ],
    follow: ['Company annual reports and investor days',
      'Consulting firm insight publications', 'Business newspapers'],
  ),
  InsightPost(
    id: 'strategy-brief',
    domainId: 'strategy',
    kind: InsightKind.brief,
    title: 'Strategy interview brief: themes to know',
    dek: 'Consolidation, conglomerates, GCCs and AI\'s effect on '
        'consulting.',
    minutes: 5,
    intro: 'Strategy interviewers like candidates who can explain why a '
        'recent deal or move made sense — or did not.',
    points: [
      'Consolidation in Indian media and aviation: the Reliance–Disney '
          'media merger (creating JioStar) and the Air India–Vistara merger '
          'reshaped two industries in 2024.',
      'Conglomerate strategy: large Indian groups are expanding into '
          'energy transition, semiconductors, retail and digital platforms. '
          'Be ready to discuss synergies versus focus.',
      'Global capability centres (GCCs): multinationals have set up well '
          'over a thousand technology and operations centres in India, '
          'moving up from back-office work to product and AI roles.',
      'AI and professional services: consulting firms use generative AI '
          'for research and drafting, raising questions about the junior '
          'pyramid and pricing models.',
      'Platform competition: quick commerce, food delivery and payments '
          'show how network effects and unit economics decide winners.',
    ],
    questions: [
      'Was a recent large merger a good idea? Argue both sides.',
      'How will AI change the economics of a professional-services firm?',
    ],
    follow: ['Competition Commission of India orders',
      'Deal announcements and investor presentations'],
  ),
  // ---------------------------------------------------------------- People
  InsightPost(
    id: 'people-tools',
    domainId: 'people',
    kind: InsightKind.tools,
    title: 'HR and people-analytics tools',
    dek: 'HR systems, recruiting platforms and engagement analytics.',
    minutes: 3,
    intro: 'HR has become data-rich. Even if you are not heading into HR, '
        'managers use these systems daily for hiring, feedback and '
        'development.',
    tools: [
      ToolEntry('Workday, SAP SuccessFactors, Oracle HCM',
          'Core HR, payroll and talent management in large firms.'),
      ToolEntry('Darwinbox, Keka, Zoho People',
          'HR platforms widely used by Indian companies.'),
      ToolEntry('LinkedIn Recruiter, Naukri, applicant tracking systems',
          'Sourcing and hiring workflows.'),
      ToolEntry('Culture Amp, Qualtrics, Microsoft Viva Glint',
          'Engagement surveys and people analytics.'),
      ToolEntry('Learning platforms (Coursera, Udemy Business, LinkedIn '
          'Learning)', 'Skilling and leadership development.'),
    ],
    points: [
      'People analytics links engagement, attrition and performance data — '
          'with privacy and fairness obligations.',
      'Managers, not HR, drive most engagement: the one-to-one is the most '
          'powerful tool.',
    ],
    questions: [
      'How would you reduce attrition in a team where your best performer '
          'is difficult to work with?',
      'Tell me about a time you gave hard feedback.',
    ],
    follow: ['Labour ministry updates', 'HR trade press'],
  ),
  InsightPost(
    id: 'people-brief',
    domainId: 'people',
    kind: InsightKind.brief,
    title: 'People and leadership brief: themes to know',
    dek: 'Labour codes, AI and skills, hybrid work and the gig economy.',
    minutes: 4,
    intro: 'Leadership and HR questions increasingly connect people topics '
        'to regulation and technology.',
    points: [
      'India\'s four labour codes, consolidating many older laws on wages, '
          'industrial relations, social security and safety, were brought '
          'into force in late 2025. Know the broad aims: simplification, '
          'wider social-security coverage and more flexible employment.',
      'Gig and platform workers: the social-security code and some state '
          'laws extend benefits to delivery and ride-hailing workers — a '
          'cost and a reputational issue for platforms.',
      'AI and skills: companies are redesigning roles around AI tools; '
          'reskilling and "AI literacy" are common interview themes.',
      'Hybrid work: many firms have tightened return-to-office rules; '
          'expect questions on productivity, trust and fairness.',
      'Tech hiring has been mixed: slower hiring at some IT services firms '
          'alongside steady growth in global capability centres.',
    ],
    questions: [
      'Should a company mandate five days in the office?',
      'How would you lead a team through an AI-driven change in its work?',
    ],
    follow: ['Ministry of Labour and Employment notifications',
      'Company HR policy announcements'],
  ),
  // ------------------------------------------------------------ Analytics
  InsightPost(
    id: 'analytics-tools',
    domainId: 'analytics',
    kind: InsightKind.tools,
    title: 'Analytics and AI tools every MBA should recognise',
    dek: 'SQL, BI, cloud data platforms and generative AI.',
    minutes: 4,
    intro: 'You do not need to be an engineer, but you should know how data '
        'moves from systems to decisions, and where AI fits.',
    tools: [
      ToolEntry('SQL', 'The most useful technical skill for business '
          'analysts.'),
      ToolEntry('Excel and Power BI / Tableau / Looker',
          'Analysis and dashboards.'),
      ToolEntry('Python (pandas, scikit-learn) or R',
          'Statistics, forecasting and machine learning.'),
      ToolEntry('Snowflake, Databricks, BigQuery',
          'Cloud data warehouses and lakehouses.'),
      ToolEntry('dbt', 'Transforming raw data into reliable tables.'),
      ToolEntry('Experimentation platforms (Optimizely, Statsig and '
          'in-house tools)', 'A/B tests for products and marketing.'),
      ToolEntry('Generative AI assistants and APIs',
          'Analysis help, document work, and building AI features and '
              'agents.'),
    ],
    points: [
      'Interviewers test judgement about evidence: correlation versus '
          'causation, sample size, and what a metric can and cannot show.',
      'For AI, the business questions are use case, data access, '
          'accuracy and risk, cost, and change management.',
    ],
    questions: [
      'An A/B test shows a 2% lift with a p-value of 0.08. Do you ship?',
      'Where would you deploy generative AI first in a bank, and how would '
          'you measure success?',
    ],
    follow: ['Model and platform release notes',
      'Regulator guidance on AI and data'],
  ),
  InsightPost(
    id: 'analytics-brief',
    domainId: 'analytics',
    kind: InsightKind.brief,
    title: 'AI and analytics brief: themes to know',
    dek: 'Agents, regulation, compute and the ROI question.',
    minutes: 5,
    intro: 'Almost every interview now includes an AI question. Strong '
        'answers are specific about use cases, risks and economics.',
    points: [
      'From chat to agents: enterprises are moving from AI assistants to '
          'agents that take actions in software — with new needs for '
          'permissions, audit trails and human review.',
      'Regulation: the EU AI Act\'s obligations phase in from 2025; India '
          'has issued AI governance guidelines and its data-protection '
          'rules shape what data can be used.',
      'Compute: India\'s AI mission subsidises access to GPU capacity, and '
          'data-centre investment in India has surged.',
      'Return on investment: many companies report pilots that did not '
          'scale. Be ready to explain what separates successful deployments '
          '(clear workflow, data, measurement, adoption).',
      'Indian-language AI: models and products for Indian languages are a '
          'growing area, important for inclusion and reach.',
    ],
    questions: [
      'What is one AI product you use, and how would you improve it?',
      'What could go wrong if a company let an AI agent approve refunds?',
    ],
    follow: ['IndiaAI and MeitY announcements',
      'Company AI announcements and earnings calls'],
  ),
  // --------------------------------------------------------------- Product
  InsightPost(
    id: 'product-tools',
    domainId: 'product',
    kind: InsightKind.tools,
    title: 'The product manager\'s toolkit',
    dek: 'Planning, design, analytics, experimentation and AI prototyping.',
    minutes: 4,
    intro: 'Product managers coordinate discovery, delivery and measurement. '
        'The tools mirror those three jobs.',
    tools: [
      ToolEntry('Jira, Linear, Asana', 'Backlogs and delivery tracking.'),
      ToolEntry('Confluence, Notion', 'Specs, decisions and documentation.'),
      ToolEntry('Figma, Miro', 'Design, prototyping and workshops.'),
      ToolEntry('Amplitude, Mixpanel, Pendo', 'Product analytics and '
          'in-app guidance.'),
      ToolEntry('LaunchDarkly and feature flags',
          'Gradual roll-outs and experiments.'),
      ToolEntry('Dovetail, user-research platforms',
          'Organising customer interviews and insights.'),
      ToolEntry('AI coding and prototyping tools',
          'Turning ideas into clickable prototypes in hours.'),
    ],
    points: [
      'PMs are judged on outcomes, not output: define the metric before '
          'the feature.',
      'AI prototyping lets PMs test ideas with users before engineering '
          'builds them — a common interview talking point.',
    ],
    questions: [
      'How would you prioritise three features with one sprint left?',
      'Design a product for first-time UPI users in small towns.',
    ],
    follow: ['Product launch announcements', 'Company engineering blogs'],
  ),
  InsightPost(
    id: 'product-brief',
    domainId: 'product',
    kind: InsightKind.brief,
    title: 'Product brief: themes to know',
    dek: 'AI-first products, digital public infrastructure and the '
        'quick-commerce race.',
    minutes: 4,
    intro: 'Product interviews ask you to critique, design and prioritise. '
        'Current examples make your answers concrete.',
    points: [
      'AI-first products: assistants inside existing apps, and new products '
          'built around agents, are redefining user experience — and the PM '
          'role (evaluation, safety, cost per query).',
      'India\'s digital public infrastructure — UPI, Aadhaar, DigiLocker, '
          'Account Aggregator, ONDC — lets products build on shared rails. '
          'UPI handles the majority of India\'s digital payments.',
      'Quick commerce and super-apps compete on speed, assortment and '
          'habit; product teams optimise search, substitutions and delivery '
          'promise accuracy.',
      'Privacy by design: consent flows and data minimisation are now '
          'product requirements under the data-protection rules.',
    ],
    questions: [
      'What metric would you use to judge an AI assistant inside a banking '
          'app?',
      'Critique a product you used this week.',
    ],
    follow: ['NPCI statistics', 'Product teams\' release notes'],
  ),
  // -------------------------------------------------------------- Startups
  InsightPost(
    id: 'startups-tools',
    domainId: 'startups',
    kind: InsightKind.tools,
    title: 'Start-up and VC tools',
    dek: 'Where founders and investors find data and run the company.',
    minutes: 3,
    intro: 'Whether you join a start-up, a VC fund or a corporate venture '
        'team, these are the tools you will meet.',
    tools: [
      ToolEntry('Tracxn, Venture Intelligence, Inc42 and Entrackr data',
          'Indian start-up funding and company data.'),
      ToolEntry('Crunchbase, PitchBook', 'Global venture and private-market '
          'data.'),
      ToolEntry('Carta and cap-table tools', 'Ownership, options and '
          'dilution.'),
      ToolEntry('Razorpay, Cashfree, Stripe', 'Payments and billing.'),
      ToolEntry('Zoho, Freshworks, HubSpot', 'Affordable CRM and operations '
          'software.'),
      ToolEntry('Spreadsheet models with cohort analysis',
          'Unit economics: CAC, payback, retention and burn.'),
    ],
    points: [
      'Investors look at growth, retention cohorts, burn multiple and '
          'runway — be fluent in all four.',
      'A cap table exercise (who owns what after two rounds and an option '
          'pool) is a common interview question.',
    ],
    questions: [
      'A start-up has ₹2 crore and burns ₹20 L a month. When should it '
          'raise?',
      'Which Indian start-up would you invest in, and what would worry you?',
    ],
    follow: ['Start-up news sites', 'DPIIT Startup India updates'],
  ),
  InsightPost(
    id: 'startups-brief',
    domainId: 'startups',
    kind: InsightKind.brief,
    title: 'Start-up and VC brief: themes to know',
    dek: 'Funding recovery, IPOs, reverse-flipping and profitability.',
    minutes: 4,
    intro: 'Start-up conversations in interviews often turn to funding '
        'cycles and whether a company\'s model is sustainable.',
    points: [
      'After the 2022–23 funding slowdown, investors favour capital '
          'efficiency: path to profitability, lower burn and strong '
          'retention.',
      'Public markets: several consumer-technology companies listed in '
          'India in 2024–25 (food delivery, mobility, broking and others), '
          'giving investors exits and setting valuation benchmarks.',
      'Reverse-flipping: a number of start-ups moved their holding company '
          'back to India from abroad, ahead of Indian listings.',
      'AI start-ups attract a large share of global venture funding; in '
          'India, applied AI and SaaS for global markets are active areas.',
      'Deep tech and manufacturing start-ups (space, defence, EVs, '
          'semiconductors) benefit from policy support and patient capital.',
    ],
    questions: [
      'Why might a start-up choose to list in India rather than the US?',
      'Is quick commerce a good business? Defend your view with unit '
          'economics.',
    ],
    follow: ['Company DRHPs on SEBI\'s website', 'Funding trackers'],
  ),
  // ------------------------------------------------------------------ ERP
  InsightPost(
    id: 'erp-tools',
    domainId: 'erp',
    kind: InsightKind.tools,
    title: 'ERP systems explained for managers',
    dek: 'What SAP, Oracle, Microsoft, Zoho and Tally do — and why it '
        'matters to you.',
    minutes: 4,
    intro: 'An ERP (enterprise resource planning) system records every '
        'business transaction in one database: sales orders, purchases, '
        'production, inventory, payroll and the ledger. Many MBA programmes '
        'use ERP simulations — including SAP-based games such as ERPsim — '
        'because the same discipline applies in real companies.',
    tools: [
      ToolEntry('SAP S/4HANA (modules such as SD, MM, PP, FI/CO)',
          'Used by many large enterprises worldwide.'),
      ToolEntry('Oracle Fusion Cloud ERP, Oracle NetSuite',
          'Large-enterprise and mid-market cloud ERP.'),
      ToolEntry('Microsoft Dynamics 365', 'ERP and CRM for mid-sized and '
          'large firms.'),
      ToolEntry('Zoho, Odoo', 'Affordable, modular business software.'),
      ToolEntry('TallyPrime', 'Accounting and GST compliance for many Indian '
          'small businesses.'),
      ToolEntry('Process mining (Celonis, SAP Signavio)',
          'Finding bottlenecks in how ERP processes really run.'),
      ToolEntry('AI copilots in ERP (for example SAP Joule)',
          'Natural-language queries and task automation.'),
    ],
    points: [
      'ERP links functions: a sales order reserves stock, triggers '
          'production and purchasing, and posts to finance. Knowing that '
          'chain is the main skill an ERP simulation teaches.',
      'Common transaction codes and report names differ by vendor; the '
          'concepts (bill of materials, MRP, goods receipt, invoice '
          'matching) do not.',
    ],
    questions: [
      'Walk me through order-to-cash and procure-to-pay.',
      'Why do ERP implementations often run over budget?',
    ],
    follow: ['Vendor product roadmaps', 'GSTN e-invoicing updates'],
  ),
  InsightPost(
    id: 'erp-brief',
    domainId: 'erp',
    kind: InsightKind.brief,
    title: 'ERP and digital operations brief: themes to know',
    dek: 'The S/4HANA migration wave, cloud ERP, AI and e-invoicing.',
    minutes: 4,
    intro: 'ERP topics come up in consulting, operations and finance '
        'interviews, especially for technology-consulting roles.',
    points: [
      'SAP has set 2027 as the end of mainstream maintenance for its older '
          'ECC system (with extended options to 2030), driving a large '
          'wave of S/4HANA migrations — a major source of consulting work.',
      'Cloud ERP: vendors push subscription, cloud-hosted ERP with '
          'standard processes ("clean core") instead of heavy '
          'customisation.',
      'AI in ERP: assistants that answer questions over ERP data and '
          'automate routine steps such as invoice matching are being added '
          'by all major vendors.',
      'India\'s GST e-invoicing has expanded to smaller businesses over '
          'time, making clean ERP and accounting data a compliance need.',
    ],
    questions: [
      'A client wants to customise its new ERP heavily. What do you advise?',
      'How would you measure whether an ERP implementation was a success?',
    ],
    follow: ['Vendor announcements', 'GST council and GSTN updates'],
  ),
];

List<InsightPost> postsFor(String domainId) =>
    insightPosts.where((p) => p.domainId == domainId).toList();

InsightPost? postById(String id) {
  for (final p in insightPosts) {
    if (p.id == id) return p;
  }
  return null;
}
