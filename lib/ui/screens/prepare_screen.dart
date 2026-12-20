import 'package:flutter/material.dart';

import '../../content/catalog.dart';
import '../../data/models.dart';
import '../../engine/registry.dart';
import '../session_router.dart';
import '../store_scope.dart';
import '../widgets/case_brief_card.dart';
import '../widgets/common.dart';
import 'concept_screen.dart';
import 'onboarding_screen.dart';

/// Prepare (journey steps: check prerequisites → read the brief and data →
/// record objective, assumptions and initial strategy).
class PrepareScreen extends StatefulWidget {
  const PrepareScreen({super.key, required this.sessionId});
  final String sessionId;

  @override
  State<PrepareScreen> createState() => _PrepareScreenState();
}

class _PrepareScreenState extends State<PrepareScreen> {
  int _step = 0;
  final Map<int, int> _answers = {};
  bool _checked = false;
  late SessionPlan _plan;
  bool _init = false;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final s = store.session(widget.sessionId);
    if (s == null) {
      return const Scaffold(body: Center(child: Text('Session not found')));
    }
    if (!_init) {
      _init = true;
      _plan = s.plan;
      _answers.addAll(s.readinessAnswers);
      _checked = s.readinessAnswers.isNotEmpty;
      if (_checked) _step = 1;
    }
    final info = scenarioById(s.scenarioId);
    return Scaffold(
      appBar: AppBar(
        title: Text(info.title),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(value: (_step + 1) / 3),
        ),
      ),
      body: switch (_step) {
        0 => _readiness(info, s),
        1 => _brief(info, s),
        _ => _planStep(info, s),
      },
    );
  }

  Widget _readiness(ScenarioInfo info, SimSession s) {
    final qs = info.readinessCheck;
    final wrong = [
      for (var i = 0; i < qs.length; i++)
        if (_answers[i] != null && _answers[i] != qs[i].correct) qs[i]
    ];
    return PageBody(
      maxWidth: 760,
      children: [
        Text('Readiness check', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        const Text('Two quick questions on the ideas this scenario builds on. '
            'Your answers only shape suggestions for what to review.'),
        const SizedBox(height: 12),
        for (var i = 0; i < qs.length; i++)
          McqCard(
            index: i,
            mcq: qs[i],
            selected: _answers[i],
            revealed: _checked,
            onSelect: _checked ? null : (v) => setState(() => _answers[i] = v),
          ),
        if (_checked && wrong.isNotEmpty)
          SectionCard(
            title: 'Worth a quick review',
            child: Wrap(
              spacing: 8,
              children: [
                for (final id in wrong.map((q) => q.conceptId).toSet())
                  if (conceptById(id) case final c?)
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
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (!_checked)
              FilledButton(
                onPressed: _answers.length == qs.length
                    ? () async {
                        await context.storeRead
                            .saveReadiness(s.id, Map.of(_answers));
                        setState(() => _checked = true);
                      }
                    : null,
                child: const Text('Check answers'),
              )
            else
              FilledButton(
                onPressed: () => setState(() => _step = 1),
                child: const Text('Continue to the brief'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _brief(ScenarioInfo info, SimSession s) {
    final engine = engineFor(s.scenarioId);
    final brief = context.store.briefFor(s, s.initialState, 1);
    final a = context.store.assignment(s.assignmentId);
    return PageBody(
      maxWidth: 820,
      children: [
        Row(children: [
          Expanded(
            child: Text('Business brief',
                style: Theme.of(context).textTheme.titleLarge),
          ),
          const SimulatedBadge(label: 'FICTIONAL'),
        ]),
        const SizedBox(height: 8),
        if (a != null && a.instructions.isNotEmpty)
          SectionCard(
            title: 'Instructions from your instructor',
            child: Text(a.instructions),
          ),
        if (context.store.practiceCase(s.caseId) case final c?)
          CaseBriefCard(c),
        SectionCard(
          title: 'Your role: ${info.role}',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.store.caseTextFor(s, info.context)),
              const SizedBox(height: 8),
              const Text('Objectives',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              BulletList(info.objectives),
              const SizedBox(height: 8),
              Text('${info.structure}. ${info.decisionsSummary}.'),
            ],
          ),
        ),
        for (final doc in brief.evidence.where((d) => d.table.isNotEmpty).take(2))
          SectionCard(
            title: doc.title,
            subtitle: doc.body,
            child: DataTableView(doc.table),
          ),
        SectionCard(
          title: 'Constraints and model rules',
          child: BulletList(engine.assumptions),
        ),
        SectionCard(
          title: 'Order of events in each ${engine.roundUnit.toLowerCase()}',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < engine.orderOfEvents.length; i++)
                Text('${i + 1}. ${engine.orderOfEvents[i]}'),
            ],
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
                onPressed: () => setState(() => _step = 0),
                child: const Text('Back')),
            const SizedBox(width: 8),
            FilledButton(
                onPressed: () => setState(() => _step = 2),
                child: const Text('Record my plan')),
          ],
        ),
      ],
    );
  }

  Widget _planStep(ScenarioInfo info, SimSession s) {
    return PageBody(
      maxWidth: 760,
      children: [
        Text('Your plan', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        const Text('A few sentences each. You will compare these with what '
            'happens in your debrief.'),
        const SizedBox(height: 16),
        JournalField(
          label: 'Objective',
          hint: 'What are you trying to achieve over the whole scenario?',
          initial: _plan.objective,
          maxLength: 400,
          onChanged: (v) => setState(() => _plan = SessionPlan(
              objective: v,
              assumptions: _plan.assumptions,
              strategy: _plan.strategy)),
        ),
        JournalField(
          label: 'Key assumptions',
          hint: 'What do you believe about customers, costs, or timing?',
          initial: _plan.assumptions,
          maxLength: 400,
          onChanged: (v) => setState(() => _plan = SessionPlan(
              objective: _plan.objective,
              assumptions: v,
              strategy: _plan.strategy)),
        ),
        JournalField(
          label: 'Initial strategy',
          hint: 'How will you approach the first decisions?',
          initial: _plan.strategy,
          maxLength: 400,
          onChanged: (v) => setState(() => _plan = SessionPlan(
              objective: _plan.objective,
              assumptions: _plan.assumptions,
              strategy: v)),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
                onPressed: () => setState(() => _step = 1),
                child: const Text('Back')),
            const SizedBox(width: 8),
            FilledButton.icon(
              icon: const Icon(Icons.play_arrow),
              onPressed: _plan.isComplete
                  ? () async {
                      final ok = await guarded(context, () async {
                        await context.storeRead.savePlan(s.id, _plan);
                        return true;
                      });
                      if (ok == true && mounted) {
                        openSession(context,
                            context.storeRead.session(s.id)!,
                            replace: true);
                      }
                    }
                  : null,
              label: const Text('Enter the workspace'),
            ),
          ],
        ),
      ],
    );
  }
}
