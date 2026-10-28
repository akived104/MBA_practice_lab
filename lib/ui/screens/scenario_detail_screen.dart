import 'package:flutter/material.dart';

import '../../content/catalog.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../engine/engine.dart' show conditionLabels;
import '../../engine/registry.dart';
import '../session_router.dart';
import '../store_scope.dart';
import '../widgets/common.dart';
import 'concept_screen.dart';

/// Scenario information card (Module C) and attempt launcher.
class ScenarioDetailScreen extends StatefulWidget {
  const ScenarioDetailScreen({super.key, required this.scenarioId});
  final String scenarioId;

  @override
  State<ScenarioDetailScreen> createState() => _ScenarioDetailScreenState();
}

class _ScenarioDetailScreenState extends State<ScenarioDetailScreen> {
  String _conditions = 'standard';
  int? _timeLimit;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final info = scenarioById(widget.scenarioId);
    final engine = engineFor(info.id);
    final t = Theme.of(context);
    final attempts =
        store.mySessions.where((s) => s.scenarioId == info.id).toList();
    final faculty = store.profile?.role == UserRole.faculty;

    return Scaffold(
      appBar: AppBar(title: Text(info.title)),
      body: PageBody(
        maxWidth: 820,
        children: [
          SectionCard(
            title: 'Scenario information',
            trailing: const SimulatedBadge(label: 'FICTIONAL'),
            child: Column(
              children: [
                InfoRow('Title', info.title),
                InfoRow('Role', info.role),
                InfoRow('Context', info.context),
                InfoRow('Learning objectives',
                    info.objectives.map((o) => '• $o').join('\n')),
                InfoRow('Duration', 'Proposed ${info.durationLabel}'),
                InfoRow('Structure', info.structure),
                InfoRow('Decisions', info.decisionsSummary),
                InfoRow('Deliverable', info.deliverable),
                InfoRow('Model limitations', info.limitations),
                InfoRow('Model version', engine.version),
              ],
            ),
          ),
          SectionCard(
            title: 'Concepts you will use',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in info.conceptIds.map(conceptById).whereType<Concept>())
                  ActionChip(
                    avatar: const Icon(Icons.lightbulb_outline, size: 18),
                    label: Text(c.name),
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => ConceptScreen(conceptId: c.id))),
                  ),
              ],
            ),
          ),
          if (info.prerequisiteConceptIds.isNotEmpty)
            SectionCard(
              title: 'Before you start',
              child: Text(
                  'This scenario assumes you are comfortable with '
                  '${info.prerequisiteConceptIds.map((id) => conceptById(id)?.name ?? id).join(', ')}. '
                  'A short readiness check at the start will confirm it.'),
            ),
          SectionCard(
            title: 'Rules and assumptions',
            subtitle: 'Every result comes from these stated rules.',
            child: BulletList(engine.assumptions),
          ),
          if (faculty)
            SectionCard(
              title: 'Faculty guide',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(info.facultyGuide),
                  const SizedBox(height: 8),
                  Text('Expected misconceptions',
                      style: t.textTheme.titleSmall),
                  BulletList(info.misconceptions),
                ],
              ),
            ),
          SectionCard(
            title: 'Start a practice attempt',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Conditions', style: t.textTheme.labelLarge),
                const SizedBox(height: 4),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'standard', label: Text('Standard')),
                    ButtonSegment(
                        value: 'alternative', label: Text('Alternative')),
                  ],
                  selected: {_conditions},
                  onSelectionChanged: (s) =>
                      setState(() => _conditions = s.first),
                ),
                const SizedBox(height: 4),
                Text(
                    _conditions == 'standard'
                        ? 'The standard event schedule used in class.'
                        : 'A different schedule of events, useful for '
                            'testing whether your approach transfers.',
                    style: t.textTheme.bodySmall),
                const SizedBox(height: 12),
                Text('Round deadline', style: t.textTheme.labelLarge),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final m in [null, 5, 10, 15])
                      ChoiceChip(
                        label: Text(m == null ? 'None' : '$m min per round'),
                        selected: _timeLimit == m,
                        onSelected: (_) => setState(() => _timeLimit = m),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Begin'),
                  onPressed: () async {
                    final s = await guarded(
                        context,
                        () => store.startSession(
                            scenarioId: info.id,
                            conditions: _conditions,
                            roundTimeLimitMinutes: _timeLimit));
                    if (s != null && context.mounted) openSession(context, s);
                  },
                ),
              ],
            ),
          ),
          if (attempts.isNotEmpty)
            SectionCard(
              title: 'Your attempts',
              child: Column(
                children: [
                  for (final s in attempts)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                          '${statusLabel(s)} · ${conditionLabels[s.conditions]}'),
                      subtitle: Text('Started ${formatDateTime(s.createdAt)}'
                          '${s.replayKind != null ? ' · replay (${s.replayKind == 'same' ? 'same conditions' : 'new conditions'})' : ''}'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openSession(context, s),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
