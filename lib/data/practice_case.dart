import '../engine/engine.dart';

/// Practice cases: fresh cases the practice coach writes on top of the ten
/// simulation engines, so a student who has finished a simulation always has
/// something new to practise.
///
/// A case changes the story, never the maths. The engine still calculates
/// every number. A case sets:
/// - the company, market and situation the student reads (the engine's own
///   company name is swapped for the case's in round briefs and messages);
/// - the conditions and a fresh random seed, so events and numbers differ
///   from any earlier attempt;
/// - the difficulty: standard conditions, alternative conditions, or
///   alternative conditions with a time limit on every round.

enum CaseDifficulty { standard, harder, hardest }

extension CaseDifficultyInfo on CaseDifficulty {
  String get label => switch (this) {
        CaseDifficulty.standard => 'Standard',
        CaseDifficulty.harder => 'Harder',
        CaseDifficulty.hardest => 'Hardest',
      };

  String get explanation => switch (this) {
        CaseDifficulty.standard => 'Standard conditions with new numbers.',
        CaseDifficulty.harder =>
          'Alternative conditions: events arrive differently from the original.',
        CaseDifficulty.hardest =>
          'Alternative conditions and a $hardestRoundMinutes-minute limit on every round.',
      };

  String get conditions =>
      this == CaseDifficulty.standard ? 'standard' : 'alternative';

  int? get roundTimeLimitMinutes =>
      this == CaseDifficulty.hardest ? hardestRoundMinutes : null;
}

const hardestRoundMinutes = 10;

CaseDifficulty caseDifficultyFrom(String? s) => CaseDifficulty.values
    .firstWhere((d) => d.name == s, orElse: () => CaseDifficulty.standard);

class PracticeCase {
  const PracticeCase({
    required this.id,
    required this.scenarioId,
    required this.title,
    required this.company,
    required this.market,
    required this.setting,
    required this.twist,
    required this.difficulty,
    this.conceptId,
    this.reason = '',
    required this.createdAt,
    this.ai = false,
  });

  final String id;
  final String scenarioId;
  final String title;

  /// Fictional company the student runs in this case.
  final String company;

  /// Market, region or segment, for example "Tier-2 cities in Gujarat".
  final String market;

  /// Two to four sentences that set the scene.
  final String setting;

  /// What is different from the original simulation.
  final String twist;
  final CaseDifficulty difficulty;

  /// The concept the case is meant to practise, if any.
  final String? conceptId;

  /// Why the coach chose this case for the student.
  final String reason;
  final DateTime createdAt;

  /// Whether the AI coach wrote it (false: the offline generator).
  final bool ai;

  Map<String, dynamic> toJson() => {
        'id': id,
        'scenarioId': scenarioId,
        'title': title,
        'company': company,
        'market': market,
        'setting': setting,
        'twist': twist,
        'difficulty': difficulty.name,
        'conceptId': conceptId,
        'reason': reason,
        'createdAt': createdAt.toIso8601String(),
        'ai': ai,
      };

  factory PracticeCase.fromJson(Map<String, dynamic> j) => PracticeCase(
        id: j['id'] as String? ?? '',
        scenarioId: j['scenarioId'] as String? ?? '',
        title: j['title'] as String? ?? 'Practice case',
        company: j['company'] as String? ?? '',
        market: j['market'] as String? ?? '',
        setting: j['setting'] as String? ?? '',
        twist: j['twist'] as String? ?? '',
        difficulty: caseDifficultyFrom(j['difficulty'] as String?),
        conceptId: j['conceptId'] as String?,
        reason: j['reason'] as String? ?? '',
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        ai: j['ai'] as bool? ?? false,
      );

  /// Builds a case from the agent's `practice_case` action.
  factory PracticeCase.fromAction(Map<String, dynamic> a,
          {required String id, required DateTime at, required bool ai}) =>
      PracticeCase(
        id: id,
        scenarioId: a['scenarioId'] as String? ?? '',
        title: _clip(a['title'], 80, 'Practice case'),
        company: _clip(a['company'], 60, ''),
        market: _clip(a['market'], 80, ''),
        setting: _clip(a['setting'], 700, ''),
        twist: _clip(a['twist'], 300, ''),
        difficulty: caseDifficultyFrom(a['difficulty'] as String?),
        conceptId: (a['conceptId'] as String?)?.isEmpty ?? true
            ? null
            : a['conceptId'] as String?,
        reason: _clip(a['reason'], 300, ''),
        createdAt: at,
        ai: ai,
      );

  /// The case as text, for the debrief coach and the case card.
  String get brief => [
        if (company.isNotEmpty)
          '$company${market.isEmpty ? '' : ' ($market)'}.',
        setting,
        if (twist.isNotEmpty) 'What is different: $twist',
      ].where((s) => s.trim().isNotEmpty).join(' ');
}

String _clip(Object? v, int n, String fallback) {
  final s = (v is String ? v : '').trim();
  if (s.isEmpty) return fallback;
  return s.length <= n ? s : '${s.substring(0, n - 1)}…';
}

/// The company names each engine uses in its text, longest first. A case
/// swaps them for its own company. The team simulation names no company.
const engineCompanyNames = <String, List<String>>{
  'growing-sales-shrinking-cash': ['Aster Consumer Products', 'Aster'],
  'price-volume-dilemma': ['Ember'],
  'capacity-bottleneck': ['Corvex Furniture', 'Corvex'],
  'run-the-company': ['Saffron Trail Foods', 'Saffron Trail'],
  'fund-the-expansion': ['Lumen Diagnostics', 'Lumen'],
  'launch-limited-budget': ['Haldi & Co', 'Haldi'],
  'demand-shock': ['Monsoon Shield'],
  'survive-six-months': ['ShelfWise'],
  'supplier-agreement': ['Tiffin Trail'],
  'difficult-team': [],
};

/// Replaces the engine's company name with the case's, if there is a case.
String caseText(PracticeCase? c, String scenarioId, String text) {
  if (c == null || c.company.isEmpty) return text;
  var out = text;
  for (final name in engineCompanyNames[scenarioId] ?? const <String>[]) {
    out = out.replaceAll(RegExp('\\b${RegExp.escape(name)}\\b'), c.company);
  }
  // The short name may now sit next to the full one ("X X Foods"): tidy it.
  return out.replaceAll('${c.company} ${c.company}', c.company);
}

StakeholderMessage caseMessage(
        PracticeCase? c, String scenarioId, StakeholderMessage m) =>
    c == null
        ? m
        : StakeholderMessage(m.from, m.role, caseText(c, scenarioId, m.text),
            subject: caseText(c, scenarioId, m.subject), urgent: m.urgent);

/// The round brief as the student sees it in a case.
RoundBrief caseBrief(PracticeCase? c, String scenarioId, RoundBrief b) {
  if (c == null) return b;
  String t(String s) => caseText(c, scenarioId, s);
  return RoundBrief(
    title: t(b.title),
    situation: t(b.situation),
    tests: b.tests,
    evidence: [
      for (final e in b.evidence)
        EvidenceDoc(
          id: e.id,
          title: t(e.title),
          type: e.type,
          body: t(e.body),
          table: [
            for (final row in e.table) [for (final cell in row) t(cell)]
          ],
          code: e.code,
        )
    ],
    messages: [for (final m in b.messages) caseMessage(c, scenarioId, m)],
    headlines: [for (final h in b.headlines) t(h)],
  );
}

class _Variant {
  const _Variant(this.company, this.market, this.setting, this.twist);
  final String company;
  final String market;
  final String setting;
  final String twist;
}

/// Hand-written case settings the offline coach picks from. All companies
/// are fictional.
const _offlineVariants = <String, List<_Variant>>{
  'growing-sales-shrinking-cash': [
    _Variant(
        'Kesar Home Essentials',
        'Modern trade in western India',
        'Orders from two supermarket chains have doubled in a quarter, but '
            'both pay on long credit and your warehouse is filling up.',
        'Your biggest customer is asking for longer credit terms.'),
    _Variant(
        'Nilgiri Brew Co',
        'Packaged tea for south Indian distributors',
        'A festive-season push has lifted sales, and distributors want '
            'stock on credit before the rush.',
        'Growth looks great on paper while the bank balance falls.'),
  ],
  'price-volume-dilemma': [
    _Variant(
        'Tavo Appliances',
        'Online sales in metro cities',
        'Your mid-range appliance is losing share to a cheaper rival, and '
            'the sales team wants a price cut.',
        'Margins are thinner than in the original, so every rupee off the '
            'price hurts more.'),
    _Variant(
        'Rasoi Smart',
        'Tier-2 cities in north India',
        'A new competitor has launched with aggressive pricing just before '
            'the wedding season.',
        'Customers here are more price-sensitive.'),
  ],
  'capacity-bottleneck': [
    _Variant(
        'Teakline Interiors',
        'Office furniture for co-working spaces',
        'A rush of co-working orders has hit one assembly step, and lead '
            'times are slipping.',
        'Late deliveries cost more because corporate buyers cancel.'),
    _Variant(
        'Bastar Craftworks',
        'Export orders of handmade furniture',
        'An export buyer wants a bigger monthly volume than your workshop '
            'has ever shipped.',
        'Adding capacity takes longer to pay back.'),
  ],
  'run-the-company': [
    _Variant(
        'Millet Mornings',
        'Healthy snacks in metro supermarkets',
        'You run every function of a growing snack-bar maker, from sales '
            'orders to materials and the books.',
        'Raw-material prices are less predictable this year.'),
    _Variant(
        'Deccan Crunch',
        'Quick-commerce apps in Hyderabad and Pune',
        'Quick-commerce apps want fast replenishment, and your planning '
            'has to keep up.',
        'Customers expect shorter delivery times.'),
  ],
  'fund-the-expansion': [
    _Variant(
        'Arogya Labs',
        'Diagnostic centres in Tier-2 cities',
        'Your profitable chain of labs is weighing new centres funded with '
            'debt, equity or cash.',
        'The new cities are less proven, so forecasts are less certain.'),
    _Variant(
        'Pulse Imaging',
        'Radiology centres in Kerala',
        'Investors are keen, but the founders worry about giving up '
            'control.',
        'Interest rates are higher than in the original.'),
  ],
  'launch-limited-budget': [
    _Variant(
        'Kumkum Botanicals',
        'Direct-to-consumer haircare',
        'You are launching a new haircare range online with a fixed '
            'marketing budget.',
        'Customer acquisition is costlier in this category.'),
    _Variant(
        'Neem & Nectar',
        'Natural skincare for college students',
        'A small budget has to win first customers before a funding round.',
        'Repeat purchase matters more than first-month sales.'),
  ],
  'demand-shock': [
    _Variant(
        'Swachh Shield',
        'Hand sanitiser distribution in north India',
        'A sudden health scare sends orders soaring across your '
            'distribution chain.',
        'Retailers over-order when they panic, so signals are noisier.'),
    _Variant(
        'Thanda Cool',
        'Room coolers in central India',
        'An early heatwave has retailers clamouring for stock.',
        'The peak may end as suddenly as it started.'),
  ],
  'survive-six-months': [
    _Variant(
        'StockSathi',
        'Inventory app for kirana stores',
        'Your subscription app has six months of runway and a board asking '
            'for a plan.',
        'Churn is higher among the smallest stores.'),
    _Variant(
        'KhataBook Lite',
        'Bookkeeping app for small traders',
        'Investors have gone quiet, and you must stretch the cash you have.',
        'A big customer could pay up front if you discount.'),
  ],
  'supplier-agreement': [
    _Variant(
        'Dabba Express',
        'Cloud kitchens in Bengaluru',
        'You are negotiating a year-long supply deal for your main '
            'ingredients.',
        'Your supplier has another buyer interested.'),
    _Variant(
        'Thali Junction',
        'Office-lunch kitchens in Mumbai',
        'Your packaging supplier wants a price rise, and you need a deal '
            'before the next quarter.',
        'Switching suppliers would take longer than in the original.'),
  ],
  'difficult-team': [
    _Variant(
        'Kite Analytics',
        'A consulting firm\'s data team',
        'You lead a small team whose top performer delivers results but '
            'upsets colleagues.',
        'A key client deadline is close, so losing anyone is costly.'),
    _Variant(
        'Saarthi Health Tech',
        'A product team at a health-tech start-up',
        'Your strongest engineer keeps overriding teammates in reviews.',
        'Two quieter team members are thinking of leaving.'),
  ],
};

/// The offline coach's case: picks a simulation the student has finished,
/// or else the first open one, and raises the difficulty each time.
///
/// [sims] are the snapshot's simulations (id, title, completed), [cases] the
/// student's existing cases, [weakConceptId] a concept to practise.
PracticeCase offlinePracticeCase({
  required List<Map<String, dynamic>> sims,
  required List<PracticeCase> cases,
  required String id,
  required DateTime at,
  String? weakConceptId,
  Map<String, List<String>> conceptsBySim = const {},
}) {
  // Played at least once (finished, or reached the debrief).
  int done(Map<String, dynamic> s) => [
        (s['completed'] as num? ?? 0).toInt(),
        (s['attempts'] as num? ?? 0).toInt()
      ].reduce((a, b) => a > b ? a : b);
  int casesFor(String sid) => cases.where((c) => c.scenarioId == sid).length;
  final known = sims.where((s) => _offlineVariants.containsKey(s['id'])).toList();
  // Prefer a simulation that teaches the weak concept, then one the student
  // has finished but has had fewest cases for.
  Map<String, dynamic>? pick;
  if (weakConceptId != null) {
    final teach = known
        .where((s) => (conceptsBySim[s['id']] ?? const []).contains(weakConceptId))
        .toList()
      ..sort((a, b) => casesFor(a['id']).compareTo(casesFor(b['id'])));
    if (teach.isNotEmpty) pick = teach.first;
  }
  if (pick == null) {
    final finished = known.where((s) => done(s) > 0).toList()
      ..sort((a, b) => casesFor(a['id']).compareTo(casesFor(b['id'])));
    pick = finished.isNotEmpty
        ? finished.first
        : (known.isNotEmpty ? known.first : null);
  }
  final sid = (pick?['id'] as String?) ?? _offlineVariants.keys.first;
  final n = casesFor(sid);
  final variants = _offlineVariants[sid]!;
  final v = variants[n % variants.length];
  final level = ((done(pick ?? const {}) > 0 ? 1 : 0) + n).clamp(0, 2);
  final difficulty = CaseDifficulty.values[level];
  final simTitle = pick?['title'] as String? ?? 'this simulation';
  return PracticeCase(
    id: id,
    scenarioId: sid,
    title: '${v.company}: $simTitle',
    company: v.company,
    market: v.market,
    setting: v.setting,
    twist: v.twist,
    difficulty: difficulty,
    conceptId: weakConceptId != null &&
            (conceptsBySim[sid] ?? const []).contains(weakConceptId)
        ? weakConceptId
        : null,
    reason: done(pick ?? const {}) > 0
        ? 'You have finished $simTitle, so this case uses the same model '
            'with a new company and ${difficulty.label.toLowerCase()} conditions.'
        : 'A new setting for $simTitle.',
    createdAt: at,
  );
}
