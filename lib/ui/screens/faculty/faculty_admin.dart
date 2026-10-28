import 'package:flutter/material.dart';

import '../../../content/catalog.dart';
import '../../../core/format.dart';
import '../../../data/models.dart';
import '../../../engine/registry.dart';
import '../../store_scope.dart';
import '../../widgets/common.dart';

/// Template-based scenario drafting with an expert-review workflow.
/// Unrestricted authoring is intentionally not offered.
class AuthoringTab extends StatelessWidget {
  const AuthoringTab({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    return PageBody(
      children: [
        const Text('Propose a scenario variant from an internal template. '
            'Drafts move through instructional design, subject-expert review, '
            'technical and accounting checks, and a pilot before release. '
            'Approved drafts are implemented as a new, versioned model by the '
            'platform team; nothing here changes live model rules.'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in scenarios)
              OutlinedButton.icon(
                icon: const Icon(Icons.add),
                label: Text('From "${s.title}"'),
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => DraftEditor(
                            draft: ScenarioDraft(
                                id: newId('draft'),
                                templateId: s.id,
                                title: '${s.title} (variant)',
                                objectives: s.objectives.join('\n'),
                                context: s.context,
                                misconceptions: s.misconceptions.join('\n'),
                                updatedAt: DateTime.now())))),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (store.scenarioDrafts.isEmpty)
          const EmptyState(
              icon: Icons.edit_document, title: 'No drafts in review'),
        for (final d in store.scenarioDrafts)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: const Icon(Icons.description_outlined),
              title: Text(d.title),
              subtitle: Text('Template: ${scenarioById(d.templateId).title} · '
                  '${reviewStageLabels[d.stage]} · updated '
                  '${formatDate(d.updatedAt)}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => DraftEditor(
                          draft: ScenarioDraft.fromJson(d.toJson())))),
            ),
          ),
      ],
    );
  }
}

class DraftEditor extends StatefulWidget {
  const DraftEditor({super.key, required this.draft});
  final ScenarioDraft draft;

  @override
  State<DraftEditor> createState() => _DraftEditorState();
}

class _DraftEditorState extends State<DraftEditor> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final d = widget.draft;
    final t = Theme.of(context);
    final stages = ReviewStage.values;
    final idx = stages.indexOf(d.stage);
    final locked = d.stage == ReviewStage.approved;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scenario draft'),
        actions: [
          IconButton(
            tooltip: 'Delete draft',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              await store.deleteScenarioDraft(d.id);
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
      body: PageBody(
        maxWidth: 760,
        children: [
          Stepper(
            physics: const NeverScrollableScrollPhysics(),
            currentStep: idx,
            controlsBuilder: (_, _) => const SizedBox.shrink(),
            steps: [
              for (final s in stages)
                Step(
                  title: Text(reviewStageLabels[s]!),
                  content: const SizedBox.shrink(),
                  isActive: stages.indexOf(s) <= idx,
                  state: stages.indexOf(s) < idx
                      ? StepState.complete
                      : StepState.indexed,
                ),
            ],
          ),
          JournalField(
              label: 'Title',
              initial: d.title,
              maxLines: 1,
              enabled: !locked,
              onChanged: (v) => d.title = v),
          JournalField(
              label: 'Learning objectives (one per line)',
              initial: d.objectives,
              minLines: 3,
              maxLines: 8,
              enabled: !locked,
              onChanged: (v) => d.objectives = v),
          JournalField(
              label: 'Business context',
              initial: d.context,
              minLines: 2,
              maxLines: 6,
              enabled: !locked,
              onChanged: (v) => d.context = v),
          JournalField(
              label: 'Proposed events and parameter changes',
              hint: 'Describe changes; the platform team implements and '
                  'tests them as a new model version.',
              initial: d.eventNotes,
              minLines: 3,
              maxLines: 8,
              enabled: !locked,
              onChanged: (v) => d.eventNotes = v),
          JournalField(
              label: 'Expected misconceptions',
              initial: d.misconceptions,
              minLines: 2,
              maxLines: 6,
              enabled: !locked,
              onChanged: (v) => d.misconceptions = v),
          SectionCard(
            title: 'Review log',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (d.reviewLog.isEmpty)
                  Text('No entries yet.', style: t.textTheme.bodySmall),
                for (final e in d.reviewLog) Text('• $e'),
                if (!locked) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _note,
                    decoration: const InputDecoration(
                        labelText: 'Reviewer note for this stage'),
                  ),
                ],
              ],
            ),
          ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: [
              OutlinedButton(
                onPressed: () async {
                  await store.saveScenarioDraft(d);
                  if (context.mounted) showMessage(context, 'Draft saved');
                },
                child: const Text('Save'),
              ),
              if (idx > 0 && !locked)
                OutlinedButton(
                  onPressed: () async {
                    d.reviewLog.add('${formatDate(DateTime.now())} · returned '
                        'to ${reviewStageLabels[stages[idx - 1]]}'
                        '${_note.text.isNotEmpty ? ': ${_note.text}' : ''}');
                    d.stage = stages[idx - 1];
                    _note.clear();
                    await store.saveScenarioDraft(d);
                    setState(() {});
                  },
                  child: const Text('Return to previous stage'),
                ),
              if (!locked)
                FilledButton(
                  onPressed: () async {
                    d.reviewLog.add('${formatDate(DateTime.now())} · '
                        '${reviewStageLabels[d.stage]} signed off by '
                        '${store.profile?.name}'
                        '${_note.text.isNotEmpty ? ': ${_note.text}' : ''}');
                    d.stage = stages[idx + 1];
                    _note.clear();
                    await store.saveScenarioDraft(d);
                    setState(() {});
                  },
                  child: Text('Sign off: ${reviewStageLabels[d.stage]}'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Administration: platform metrics, demo data, data rights.
class AdminTab extends StatelessWidget {
  const AdminTab({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final m = store.productMetrics();
    final demo = store.sessions.where((s) => s.demo).length;
    return PageBody(
      children: [
        SectionCard(
          title: 'Product metrics',
          subtitle: 'Time spent, badges and simulated profit are not evidence '
              'of learning',
          child: DataTableView([
            ['Metric', 'Value'],
            ['Scenario starts', '${m['started']}'],
            ['Start-to-completion rate',
                formatPercent(m['completionRate']!, decimals: 0)],
            ['Reflection completion',
                formatPercent(m['reflectionRate']!, decimals: 0)],
            ['Students attempting a second scenario', '${m['secondScenario']}'],
            ['Replays', '${m['replays']}'],
            ['Replays with a changed rationale', '${m['replaysChangedRationale']}'],
            ['Scenarios reused across assignments', '${m['facultyReuse']}'],
            ['Calculation errors', '${m['calculationErrors']}'],
            ['Feedback challenges', '${m['feedbackChallenges']}'],
          ]),
        ),
        SectionCard(
          title: 'Content and model versions',
          child: DataTableView([
            ['Scenario', 'Model version', 'Status'],
            for (final s in scenarios)
              [s.title, engineFor(s.id).version, 'Released'],
          ]),
        ),
        SectionCard(
          title: 'Demo class data',
          subtitle: 'Generated attempts, clearly labelled, for exploring the '
              'dashboard and review tools',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('$demo demo attempts'),
              FilledButton.tonal(
                onPressed: () async {
                  final n = await store.generateDemoClass();
                  if (context.mounted) {
                    showMessage(context, 'Generated $n demo attempts');
                  }
                },
                child: const Text('Generate demo class'),
              ),
              OutlinedButton(
                onPressed: demo == 0 ? null : store.clearDemoData,
                child: const Text('Clear demo data'),
              ),
            ],
          ),
        ),
        SectionCard(
          title: 'Accounts and data',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('This build stores data on the device. Institution '
                  'accounts, single sign-on and cross-device sync require the '
                  'server deployment described in the README.'),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.download_outlined),
                label: const Text('Export all data (JSON)'),
                onPressed: () => showTextExport(context,
                    title: 'All data', text: store.exportAllData()),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
