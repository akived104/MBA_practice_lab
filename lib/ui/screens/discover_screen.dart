import 'package:flutter/material.dart';

import '../../content/catalog.dart';
import '../../data/models.dart';
import '../store_scope.dart';
import '../widgets/common.dart';
import 'concept_screen.dart';
import 'scenario_detail_screen.dart';

class DiscoverScreen extends StatelessWidget {
  const DiscoverScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Discover'),
          bottom: const TabBar(tabs: [
            Tab(text: 'Scenarios'),
            Tab(text: 'Concept map'),
            Tab(text: 'Roadmap'),
          ]),
        ),
        body: const TabBarView(children: [
          ScenarioLibrary(),
          ConceptMap(),
          _Roadmap(),
        ]),
      ),
    );
  }
}

/// Scenario library (Module C) with the filters listed in the spec.
class ScenarioLibrary extends StatefulWidget {
  const ScenarioLibrary({super.key});

  @override
  State<ScenarioLibrary> createState() => _ScenarioLibraryState();
}

class _ScenarioLibraryState extends State<ScenarioLibrary> {
  String? _subject;
  String? _concept;
  String? _role;
  String? _industry;
  String? _difficulty;
  int? _maxMinutes;
  String? _mode; // individual | team
  DecisionStyle? _style;
  String? _source; // assigned | self
  bool _showFilters = false;

  int get _activeFilters => [
        _subject,
        _concept,
        _role,
        _industry,
        _difficulty,
        _maxMinutes,
        _mode,
        _style,
        _source
      ].where((x) => x != null).length;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final assignedIds = store.assignments
        .where((a) => a.status != AssignmentStatus.closed)
        .map((a) => a.scenarioId)
        .toSet();
    final list = scenarios.where((s) {
      if (_subject != null && s.subjectId != _subject) return false;
      if (_concept != null && !s.conceptIds.contains(_concept)) return false;
      if (_role != null && s.role != _role) return false;
      if (_industry != null && s.industry != _industry) return false;
      if (_difficulty != null && s.difficulty != _difficulty) return false;
      if (_maxMinutes != null && s.durationMinutes > _maxMinutes!) return false;
      if (_mode == 'team' && !s.teamMode) return false;
      if (_style != null && s.style != _style) return false;
      if (_source == 'assigned' && !assignedIds.contains(s.id)) return false;
      if (_source == 'self' && assignedIds.contains(s.id)) return false;
      return true;
    }).toList();

    return PageBody(
      children: [
        Row(
          children: [
            Expanded(
              child: Text('${list.length} of ${scenarios.length} scenarios',
                  style: Theme.of(context).textTheme.titleSmall),
            ),
            if (_activeFilters > 0)
              TextButton(
                onPressed: () => setState(() {
                  _subject = _concept = _role = _industry = _difficulty =
                      _mode = _source = null;
                  _maxMinutes = null;
                  _style = null;
                }),
                child: const Text('Clear'),
              ),
            TextButton.icon(
              onPressed: () => setState(() => _showFilters = !_showFilters),
              icon: const Icon(Icons.filter_list),
              label: Text(_activeFilters > 0
                  ? 'Filters ($_activeFilters)'
                  : 'Filters'),
            ),
          ],
        ),
        if (_showFilters) _filters(),
        const SizedBox(height: 8),
        if (list.isEmpty)
          const EmptyState(
            icon: Icons.search_off,
            title: 'No scenarios match these filters',
            message: 'More scenarios are in development — see the Roadmap '
                'tab.',
          ),
        LayoutBuilder(builder: (context, box) {
          final columns = box.maxWidth >= 860
              ? 3
              : box.maxWidth >= 560
                  ? 2
                  : 1;
          const gap = 14.0;
          final width = (box.maxWidth - gap * (columns - 1)) / columns;
          final played = <String, bool>{};
          for (final x in store.mySessions) {
            played[x.scenarioId] = (played[x.scenarioId] ?? false) ||
                x.status == SessionStatus.completed;
          }
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final s in list)
                SizedBox(
                  width: width,
                  child: _ScenarioCard(
                    info: s,
                    assigned: assignedIds.contains(s.id),
                    status: !played.containsKey(s.id)
                        ? null
                        : played[s.id]!
                            ? 'Completed'
                            : 'In progress',
                  ),
                ),
            ],
          );
        }),
      ],
    );
  }

  Widget _filters() {
    Widget dropdown<T>(String label, T? value, List<(T, String)> items,
            ValueChanged<T?> onChanged) =>
        SizedBox(
          width: 220,
          child: DropdownButtonFormField<T>(
            initialValue: value,
            isExpanded: true,
            decoration: InputDecoration(labelText: label, isDense: true),
            items: [
              DropdownMenuItem<T>(value: null, child: const Text('Any')),
              for (final i in items)
                DropdownMenuItem<T>(value: i.$1, child: Text(i.$2)),
            ],
            onChanged: (v) => setState(() => onChanged(v)),
          ),
        );
    final roles = scenarios.map((s) => s.role).toSet();
    final industries = scenarios.map((s) => s.industry).toSet();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            dropdown<String>('Subject', _subject,
                [for (final s in subjects.where((s) => subjectAvailable(s.id))) (s.id, s.name)],
                (v) => _subject = v),
            dropdown<String>('Concept', _concept,
                [for (final c in concepts.where((c) => c.scenarioIds.isNotEmpty)) (c.id, c.name)],
                (v) => _concept = v),
            dropdown<String>('Managerial role', _role,
                [for (final r in roles) (r, r)], (v) => _role = v),
            dropdown<String>('Industry', _industry,
                [for (final i in industries) (i, i)], (v) => _industry = v),
            dropdown<String>('Difficulty', _difficulty, const [
              ('Introductory', 'Introductory'),
              ('Intermediate', 'Intermediate'),
              ('Advanced', 'Advanced'),
            ], (v) => _difficulty = v),
            dropdown<int>('Duration', _maxMinutes, const [
              (30, 'Up to 30 min'),
              (40, 'Up to 40 min'),
              (60, 'Up to 60 min'),
            ], (v) => _maxMinutes = v),
            dropdown<String>('Mode', _mode, const [
              ('individual', 'Individual'),
              ('team', 'Team'),
            ], (v) => _mode = v),
            dropdown<DecisionStyle>('Decision style', _style, const [
              (DecisionStyle.quantitative, 'Quantitative'),
              (DecisionStyle.qualitative, 'Qualitative'),
              (DecisionStyle.mixed, 'Mixed'),
            ], (v) => _style = v),
            dropdown<String>('Source', _source, const [
              ('assigned', 'Faculty assignment'),
              ('self', 'Self-directed practice'),
            ], (v) => _source = v),
          ],
        ),
      ),
    );
  }
}

/// Cover colours and icon for each subject.
(List<Color>, IconData) subjectArt(String subjectId) => switch (subjectId) {
      'finance' => (
          const [Color(0xFF0E2A47), Color(0xFF1F5F8B)],
          Icons.account_balance_wallet_outlined
        ),
      'marketing' => (
          const [Color(0xFF6A1B4D), Color(0xFFC2185B)],
          Icons.campaign_outlined
        ),
      'operations' => (
          const [Color(0xFF1B5E20), Color(0xFF1C8C84)],
          Icons.precision_manufacturing_outlined
        ),
      'supply-chain' => (
          const [Color(0xFF0D47A1), Color(0xFF0097A7)],
          Icons.local_shipping_outlined
        ),
      'general-management' => (
          const [Color(0xFF263238), Color(0xFF455A64)],
          Icons.domain_outlined
        ),
      'negotiation' => (
          const [Color(0xFF4A148C), Color(0xFF7B1FA2)],
          Icons.handshake_outlined
        ),
      'ob' || 'hr' => (
          const [Color(0xFFBF360C), Color(0xFFEF6C00)],
          Icons.groups_2_outlined
        ),
      _ => (
          const [Color(0xFF3E2723), Color(0xFF8D6E63)],
          Icons.rocket_launch_outlined
        ),
    };

class _ScenarioCard extends StatelessWidget {
  const _ScenarioCard(
      {required this.info, required this.assigned, this.status});
  final ScenarioInfo info;
  final bool assigned;

  /// 'Completed', 'In progress' or null when not started.
  final String? status;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final subject = subjects.firstWhere((s) => s.id == info.subjectId);
    final (colors, icon) = subjectArt(info.subjectId);
    final level = switch (info.difficulty) {
      'Introductory' => 1,
      'Intermediate' => 2,
      _ => 3,
    };
    final plain = MediaQuery.of(context).highContrast;
    Widget tag(String text, Color bg, Color fg) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
              color: bg, borderRadius: BorderRadius.circular(99)),
          child: Text(text,
              style: t.textTheme.labelSmall
                  ?.copyWith(color: fg, fontWeight: FontWeight.w700)),
        );
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => ScenarioDetailScreen(scenarioId: info.id))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 96,
              decoration: BoxDecoration(
                color: plain ? t.colorScheme.primary : colors.first,
                gradient: plain
                    ? null
                    : LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: colors),
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: -10,
                    bottom: -18,
                    child: Icon(icon,
                        size: 110, color: Colors.white.withValues(alpha: 0.12)),
                  ),
                  Center(child: Icon(icon, size: 40, color: Colors.white)),
                  Positioned(
                    left: 10,
                    top: 10,
                    child: Wrap(spacing: 6, children: [
                      if (assigned)
                        tag('Assigned', Colors.white, colors.first),
                      if (status != null)
                        tag(status == 'Completed' ? '✓ Completed' : status!,
                            Colors.white.withValues(alpha: 0.9), colors.first),
                    ]),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  tag(subject.name, colors.last.withValues(alpha: 0.12),
                      colors.first),
                  const SizedBox(height: 8),
                  Text(info.title,
                      style: t.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(info.role,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.bodySmall
                          ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(Icons.schedule,
                          size: 16, color: t.colorScheme.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(info.durationLabel,
                            style: t.textTheme.bodySmall),
                      ),
                      const SizedBox(width: 12),
                      Semantics(
                        label: 'Difficulty: ${info.difficulty}',
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 1; i <= 3; i++)
                              Padding(
                                padding: const EdgeInsets.only(right: 3),
                                child: Icon(Icons.circle,
                                    size: 9,
                                    color: i <= level
                                        ? colors.first
                                        : t.colorScheme.outlineVariant),
                              ),
                            const SizedBox(width: 4),
                            ExcludeSemantics(
                              child: Text(info.difficulty,
                                  style: t.textTheme.bodySmall),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Subject → Topic → Concept → Managerial decision → Scenario (Module B).
class ConceptMap extends StatelessWidget {
  const ConceptMap({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return PageBody(
      children: [
        Text('Subject → Topic → Concept → Decision → Scenario',
            style: t.textTheme.labelLarge),
        const SizedBox(height: 12),
        for (final s in subjects.where((s) => subjectAvailable(s.id)))
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ExpansionTile(
              initiallyExpanded: true,
              shape: const Border(),
              title: Text(s.name, style: t.textTheme.titleMedium),
              subtitle: Text(s.description),
              children: [
                for (final topic in concepts
                    .where((c) => c.subjectId == s.id)
                    .map((c) => c.topic)
                    .toSet())
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(topic, style: t.textTheme.titleSmall),
                        for (final c in concepts.where(
                            (c) => c.subjectId == s.id && c.topic == topic))
                          ListTile(
                            contentPadding: const EdgeInsets.only(left: 12),
                            title: Text(c.name),
                            subtitle: Text(
                                '${c.decisions.join(' · ')}'
                                '${c.scenarioIds.isNotEmpty ? '\n→ ${c.scenarioIds.map((id) => scenarioById(id).title).join(', ')}' : ''}'),
                            isThreeLine: c.scenarioIds.isNotEmpty,
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) =>
                                        ConceptScreen(conceptId: c.id))),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        Text('More subjects are in development — see the Roadmap tab.',
            style: t.textTheme.bodySmall),
      ],
    );
  }
}

class _Roadmap extends StatelessWidget {
  const _Roadmap();

  @override
  Widget build(BuildContext context) {
    final planned = subjects.where((s) => !subjectAvailable(s.id)).toList();
    return PageBody(
      children: [
        const Text('We prefer fewer, reviewed experiences over a large '
            'untested catalogue. These scenarios are in development and will '
            'be released after subject-expert review and piloting.'),
        const SizedBox(height: 12),
        for (final s in planned)
          SectionCard(
            title: s.plannedScenario,
            subtitle: s.name,
            trailing: const Pill('In development', icon: Icons.construction),
            child: Column(
              children: [
                InfoRow('Decisions', s.plannedDecisions),
                InfoRow('Intended outcome', s.plannedOutcome),
              ],
            ),
          ),
        const SectionCard(
          title: 'Integrated capstone',
          subtitle: 'Manage a growing consumer-products company',
          trailing: Pill('Planned', icon: Icons.construction),
          child: Text('A team simulation where general manager, finance, '
              'marketing, operations and people leads make interdependent '
              'quarterly decisions on pricing, marketing, production, '
              'suppliers, hiring, financing and investment.'),
        ),
      ],
    );
  }
}
