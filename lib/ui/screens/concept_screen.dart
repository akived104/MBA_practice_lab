import 'package:flutter/material.dart';

import '../../content/catalog.dart';
import '../widgets/common.dart';
import 'scenario_detail_screen.dart';

class ConceptScreen extends StatelessWidget {
  const ConceptScreen({super.key, required this.conceptId});
  final String conceptId;

  @override
  Widget build(BuildContext context) {
    final c = conceptById(conceptId)!;
    final subject = subjects.firstWhere((s) => s.id == c.subjectId);
    final t = Theme.of(context);
    final usedBy = concepts.where((x) => x.prerequisites.contains(c.id));
    return Scaffold(
      appBar: AppBar(title: Text(c.name)),
      body: PageBody(
        maxWidth: 760,
        children: [
          Text('${subject.name} › ${c.topic}', style: t.textTheme.labelLarge),
          const SizedBox(height: 8),
          Text(c.summary, style: t.textTheme.bodyLarge),
          const SizedBox(height: 16),
          if (c.prerequisites.isNotEmpty)
            SectionCard(
              title: 'Prerequisites',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in c.prerequisites.map(conceptById).whereType<Concept>())
                    ActionChip(
                      label: Text(p.name),
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => ConceptScreen(conceptId: p.id))),
                    ),
                ],
              ),
            ),
          SectionCard(
            title: 'Managerial decisions',
            child: BulletList(c.decisions, icon: Icons.gavel_outlined),
          ),
          SectionCard(
            title: 'Practise it',
            child: c.scenarioIds.isEmpty
                ? Text(usedBy.isEmpty
                    ? 'No simulation yet.'
                    : 'A foundation for: ${usedBy.map((x) => x.name).join(', ')}.')
                : Column(
                    children: [
                      for (final id in c.scenarioIds)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.play_circle_outline),
                          title: Text(scenarioById(id).title),
                          subtitle: Text(scenarioById(id).role),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) =>
                                      ScenarioDetailScreen(scenarioId: id))),
                        ),
                    ],
                  ),
          ),
          SectionCard(
            title: 'Common misconceptions',
            child: BulletList(c.misconceptions, icon: Icons.report_outlined),
          ),
          SectionCard(
            title: 'Sources and learning material',
            child: BulletList(c.sources, icon: Icons.menu_book_outlined),
          ),
        ],
      ),
    );
  }
}
