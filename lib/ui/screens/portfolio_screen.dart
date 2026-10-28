import 'package:flutter/material.dart';

import '../../content/catalog.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../engine/registry.dart';
import '../store_scope.dart';
import '../widgets/common.dart';
import '../widgets/session_views.dart';
import 'session_summary_screen.dart' show ReviewView;

/// Learning portfolio (Module H). Private by default, exportable, and
/// always labelled as simulated work.
class PortfolioScreen extends StatelessWidget {
  const PortfolioScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final items = store.portfolio
        .where((p) => store.session(p.sessionId) != null)
        .toList();
    final completedUnsaved = store.mySessions
        .where((s) =>
            s.status == SessionStatus.completed &&
            !store.portfolio.any((p) => p.sessionId == s.id))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Portfolio')),
      body: PageBody(
        children: [
          const Text('Evidence of your learning to discuss in class or '
              'interviews. Everything here is simulated work and should not '
              'be presented as real consulting, management or employment '
              'experience. Items are private unless you share them.'),
          const SizedBox(height: 16),
          if (items.isEmpty && completedUnsaved.isEmpty)
            const EmptyState(
              icon: Icons.folder_open,
              title: 'Nothing saved yet',
              message: 'Complete a scenario, then save it here with your '
                  'reasoning and reflection.',
            ),
          for (final p in items)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                leading: const Icon(Icons.article_outlined),
                title: Text(p.title),
                subtitle: Text(
                    '${scenarioById(store.session(p.sessionId)!.scenarioId).title} · '
                    '${formatDate(p.createdAt)}'),
                trailing: Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Pill(
                        p.visibility == PortfolioVisibility.private
                            ? 'Private'
                            : 'Shared with faculty',
                        icon: p.visibility == PortfolioVisibility.private
                            ? Icons.lock_outline
                            : Icons.people_outline),
                    const SimulatedBadge(),
                  ],
                ),
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => PortfolioItemScreen(artifactId: p.id))),
              ),
            ),
          if (completedUnsaved.isNotEmpty)
            SectionCard(
              title: 'Completed but not saved',
              child: Column(
                children: [
                  for (final s in completedUnsaved)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(scenarioById(s.scenarioId).title),
                      subtitle: Text(formatDate(s.completedAt ?? s.updatedAt)),
                      trailing: TextButton(
                        child: const Text('Save'),
                        onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                    PortfolioEditorScreen(sessionId: s.id))),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class PortfolioItemScreen extends StatelessWidget {
  const PortfolioItemScreen({super.key, required this.artifactId});
  final String artifactId;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final matches = store.portfolio.where((p) => p.id == artifactId);
    if (matches.isEmpty) {
      return const Scaffold(body: Center(child: Text('Item not found')));
    }
    final p = matches.first;
    final s = store.session(p.sessionId)!;
    final info = scenarioById(s.scenarioId);
    final review = store.releasedReview(s.id);
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(p.title),
        actions: [
          IconButton(
            tooltip: 'Export',
            icon: const Icon(Icons.ios_share),
            onPressed: () => showTextExport(context,
                title: 'Export (Markdown)',
                text: sessionReport(s, artifact: p, review: review)),
          ),
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => PortfolioEditorScreen(
                        sessionId: s.id, existing: p))),
          ),
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await confirm(context,
                  title: 'Delete this portfolio item?',
                  message: 'The underlying simulation attempt is kept.',
                  confirmLabel: 'Delete',
                  destructive: true);
              if (ok && context.mounted) {
                await store.deletePortfolioArtifact(p.id);
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: PageBody(
        maxWidth: 820,
        children: [
          Row(children: [
            const SimulatedBadge(label: 'SIMULATED LEARNING EXERCISE'),
            const Spacer(),
            Text(p.visibility == PortfolioVisibility.private
                ? 'Private'
                : 'Shared with faculty'),
          ]),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Scenario brief',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(info.title, style: t.textTheme.titleSmall),
                Text(info.context),
                const SizedBox(height: 8),
                InfoRow('My role', info.role),
              ],
            ),
          ),
          SectionCard(
            title: 'Selected decisions and outcomes',
            child: DecisionTimeline(session: s, rounds: p.selectedRounds),
          ),
          if (p.reasoning.isNotEmpty)
            SectionCard(title: 'Reasoning and assumptions', child: Text(p.reasoning)),
          if (p.reflection.isNotEmpty)
            SectionCard(title: 'Reflection', child: Text(p.reflection)),
          if (p.doDifferently.isNotEmpty)
            SectionCard(
                title: 'What I would do differently',
                child: Text(p.doDifferently)),
          if (review != null && p.includeFacultyFeedback)
            SectionCard(
                title: 'Faculty feedback', child: ReviewView(review: review)),
        ],
      ),
    );
  }
}

class PortfolioEditorScreen extends StatefulWidget {
  const PortfolioEditorScreen(
      {super.key, required this.sessionId, this.existing});
  final String sessionId;
  final PortfolioArtifact? existing;

  @override
  State<PortfolioEditorScreen> createState() => _PortfolioEditorScreenState();
}

class _PortfolioEditorScreenState extends State<PortfolioEditorScreen> {
  PortfolioArtifact? _a;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final s = store.session(widget.sessionId)!;
    final engine = engineFor(s.scenarioId);
    final a = _a ??= widget.existing != null
        ? PortfolioArtifact.fromJson(widget.existing!.toJson())
        : PortfolioArtifact(
          id: newId('pf'),
          sessionId: s.id,
          title: '${scenarioById(s.scenarioId).title} — '
              '${scenarioById(s.scenarioId).role}',
          selectedRounds: [for (final r in s.rounds) r.round],
          reasoning: 'Objective: ${s.plan.objective}\n'
              'Assumptions: ${s.plan.assumptions}\n'
              'Strategy: ${s.plan.strategy}',
          reflection: s.debrief.memo,
          doDifferently: s.debrief.doDifferently,
          createdAt: DateTime.now(),
        );
    final hasReview = store.releasedReview(s.id) != null;
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.existing == null
              ? 'Save to portfolio'
              : 'Edit portfolio item')),
      body: PageBody(
        maxWidth: 760,
        children: [
          JournalField(
            label: 'Title',
            initial: a.title,
            onChanged: (v) => setState(() => a.title = v),
            maxLines: 1,
          ),
          SectionCard(
            title: 'Decisions to include',
            child: Wrap(
              spacing: 8,
              children: [
                for (final r in s.rounds)
                  FilterChip(
                    label: Text('${engine.roundUnit} ${r.round}'),
                    selected: a.selectedRounds.contains(r.round),
                    onSelected: (v) => setState(() {
                      v
                          ? a.selectedRounds.add(r.round)
                          : a.selectedRounds.remove(r.round);
                      a.selectedRounds.sort();
                    }),
                  ),
              ],
            ),
          ),
          JournalField(
            label: 'Reasoning and assumptions',
            initial: a.reasoning,
            minLines: 3,
            maxLines: 8,
            onChanged: (v) => a.reasoning = v,
          ),
          JournalField(
            label: 'Reflection',
            initial: a.reflection,
            minLines: 4,
            maxLines: 12,
            onChanged: (v) => a.reflection = v,
          ),
          JournalField(
            label: '"What I would do differently"',
            initial: a.doDifferently,
            minLines: 2,
            maxLines: 4,
            onChanged: (v) => a.doDifferently = v,
          ),
          if (hasReview)
            SwitchListTile(
              title: const Text('Include faculty feedback'),
              value: a.includeFacultyFeedback,
              onChanged: (v) => setState(() => a.includeFacultyFeedback = v),
            ),
          SwitchListTile(
            title: const Text('Share with faculty'),
            subtitle: const Text('Off by default. You can change this at any '
                'time.'),
            value: a.visibility == PortfolioVisibility.sharedWithFaculty,
            onChanged: (v) => setState(() => a.visibility = v
                ? PortfolioVisibility.sharedWithFaculty
                : PortfolioVisibility.private),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: a.selectedRounds.isEmpty || a.title.trim().isEmpty
                  ? null
                  : () async {
                      await store.savePortfolioArtifact(a);
                      if (context.mounted) {
                        showMessage(context, 'Saved to your portfolio');
                        Navigator.pop(context);
                      }
                    },
              child: const Text('Save'),
            ),
          ),
        ],
      ),
    );
  }
}
