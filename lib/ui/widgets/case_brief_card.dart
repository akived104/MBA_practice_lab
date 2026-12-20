import 'package:flutter/material.dart';

import '../../content/catalog.dart';
import '../../data/practice_case.dart';
import 'common.dart';

/// The practice case's own brief, shown above the simulation's brief.
class CaseBriefCard extends StatelessWidget {
  const CaseBriefCard(this.practiceCase, {super.key});
  final PracticeCase practiceCase;

  @override
  Widget build(BuildContext context) {
    final c = practiceCase;
    final t = Theme.of(context);
    return SectionCard(
      title: 'Practice case: ${c.title}',
      subtitle: [c.company, if (c.market.isNotEmpty) c.market].join(' · '),
      trailing: Pill(c.difficulty.label, icon: Icons.auto_awesome_outlined),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(c.setting),
          if (c.twist.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('What is different: ${c.twist}',
                style: t.textTheme.bodyMedium
                    ?.copyWith(fontStyle: FontStyle.italic)),
          ],
          const SizedBox(height: 6),
          Text(
              'Your coach wrote this case on top of '
              '${scenarioById(c.scenarioId).title}. ${c.difficulty.explanation} '
              'The simulation engine calculates every number.',
              style: t.textTheme.bodySmall
                  ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}
