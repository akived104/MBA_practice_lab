import 'package:flutter/material.dart';

import '../../content/catalog.dart';
import '../../data/leaderboard.dart';
import '../../engine/registry.dart';
import '../store_scope.dart';
import '../widgets/common.dart';

/// Ranks finished attempts per simulation. Everything is local, so it
/// covers the accounts and sample class on this device; a shared class
/// leaderboard needs a backend.
class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key, this.scenarioId});
  final String? scenarioId;

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  late String _scenario = widget.scenarioId ?? scenarios.first.id;
  bool _samples = true;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final engine = engineFor(_scenario);
    final rule = leaderboardRule(engine);
    final rows = leaderboard(store.sessions, _scenario,
        currentUserId: store.auth.currentId, includeSamples: _samples);
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Leaderboard')),
      body: PageBody(
        children: [
          DropdownButtonFormField<String>(
            initialValue: _scenario,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Simulation'),
            items: [
              for (final s in scenarios)
                DropdownMenuItem(value: s.id, child: Text(s.title)),
            ],
            onChanged: (v) => setState(() => _scenario = v ?? _scenario),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Include sample class'),
            value: _samples,
            onChanged: (v) => setState(() => _samples = v),
          ),
          Text('Ranked by ${rule.label.toLowerCase()}. Each person\'s best '
              'finished attempt counts once. Only accounts on this device '
              'are included.',
              style: t.textTheme.bodySmall),
          const SizedBox(height: 12),
          if (rows.isEmpty)
            const SectionCard(
              child: Text('No finished attempts yet. Finish all rounds of '
                  'this simulation to appear here.'),
            )
          else
            Card(
              child: Column(
                children: [
                  for (var i = 0; i < rows.length; i++)
                    ListTile(
                      leading: CircleAvatar(child: Text('${i + 1}')),
                      title: Text(rows[i].isMine
                          ? '${rows[i].session.studentName} (you)'
                          : rows[i].session.studentName),
                      subtitle: Text(rows[i].session.demo
                          ? 'Sample attempt'
                          : rows[i].session.conditions == 'standard'
                              ? 'Standard conditions'
                              : 'Alternative conditions'),
                      trailing: Text(formatMetric(rule.format, rows[i].score),
                          style: t.textTheme.titleMedium),
                      selected: rows[i].isMine,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
