import 'package:flutter/material.dart';

import '../../content/catalog.dart';
import '../../core/format.dart';
import '../../data/coach.dart';
import '../../data/models.dart';
import '../../engine/registry.dart';
import '../../data/practice_case.dart';
import '../../data/practice_coach.dart';
import '../agent_snapshot.dart';
import '../session_router.dart';
import '../voice.dart';
import '../store_scope.dart';
import '../widgets/common.dart';
import 'coach_screen.dart';
import 'scenario_detail_screen.dart';

/// What the agent's tools are called in the app's words.
const _toolLabels = {
  'get_learner_overview': 'your progress',
  'list_simulations': 'the simulations',
  'list_attempts': 'your attempts',
  'get_attempt_record': 'an attempt record',
  'get_concept_mastery': 'concept mastery',
  'get_interview_history': 'interview scores',
  'propose_practice_plan': 'made a plan',
  'offer_simulation': 'picked a simulation',
  'record_drill_score': 'scored a drill',
  'create_practice_case': 'wrote a practice case',
};

const _stepLabels = {
  'simulation': 'Simulation',
  'drill': 'Drill',
  'mock_interview': 'Mock interview',
  'boardroom': 'Boardroom Challenge',
};

const _stepIcons = {
  'simulation': Icons.play_circle_outline,
  'drill': Icons.fitness_center,
  'mock_interview': Icons.record_voice_over_outlined,
  'boardroom': Icons.groups_outlined,
};

/// The practice coach: an AI agent that reads all of the student's data,
/// plans their practice, drills them on weak concepts and points them to
/// the next simulation.
class PracticeCoachScreen extends StatefulWidget {
  const PracticeCoachScreen({super.key, this.initialMessage});

  /// Sent to the coach as soon as the screen opens, for example a request
  /// for a new practice case from the end of a simulation.
  final String? initialMessage;

  @override
  State<PracticeCoachScreen> createState() => _PracticeCoachScreenState();
}

class _PracticeCoachScreenState extends State<PracticeCoachScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _offline = false;
  bool _busy = false;
  CoachException? _error;
  bool _started = false;

  @override
  void dispose() {
    _voice?.stop();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut);
      }
    });
  }

  Future<void> _ask() async {
    final store = context.storeRead;
    setState(() {
      _busy = true;
      _error = null;
    });
    _scrollToEnd();
    try {
      final backend = store.practiceBackend(offline: _offline);
      final reply = await backend.respond(
          learnerSnapshot(store), store.practiceCoach.turns);
      await store.addPracticeTurn(AgentTurn(
          'coach', reply.text, DateTime.now(),
          actions: reply.actions, looked: reply.looked, ai: reply.ai));
    } on CoachException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
      _scrollToEnd();
    }
  }

  VoiceIO? _voice;
  bool _listening = false;
  String _typedBefore = '';

  /// Speech to text into the message box, so the student can check the
  /// transcript before sending. Audio is never stored or sent.
  Future<void> _toggleMic() async {
    final v = _voice ??= voiceFactory();
    if (_listening) {
      await v.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    if (!await v.init()) {
      if (mounted) {
        showMessage(context,
            "Voice input doesn't work in this browser. Use Chrome or Edge, "
            'or the mobile app, or type your answer.');
      }
      return;
    }
    _typedBefore = _input.text.trim();
    setState(() => _listening = true);
    await v.listen((words, done) {
      if (!mounted) return;
      final text = [if (_typedBefore.isNotEmpty) _typedBefore, words].join(' ');
      _input.value = TextEditingValue(
          text: text, selection: TextSelection.collapsed(offset: text.length));
      if (done && _listening) _toggleMic();
    });
  }

  Future<void> _send([String? preset]) async {
    if (_listening && preset == null) await _toggleMic();
    if (!mounted) return;
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty || _busy) return;
    _input.clear();
    await context.storeRead
        .addPracticeTurn(AgentTurn('student', text, DateTime.now()));
    await _ask();
  }

  void _openStep(PlanStep step) {
    final store = context.storeRead;
    switch (step.kind) {
      case 'simulation':
        if (step.scenarioId == null) return;
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) =>
                    ScenarioDetailScreen(scenarioId: step.scenarioId!)));
      case 'mock_interview':
      case 'boardroom':
        if (step.attemptId == null || store.session(step.attemptId!) == null) {
          return;
        }
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => CoachScreen(
                    sessionId: step.attemptId!,
                    mode: step.kind == 'boardroom'
                        ? CoachMode.boardroom
                        : CoachMode.interview)));
      case 'drill':
        final name = step.conceptId == null
            ? 'my weakest concept'
            : conceptById(step.conceptId!)?.name ?? step.conceptId!;
        _send('Drill me on $name.');
    }
  }

  Future<void> _startCase(PracticeCase c) async {
    final store = context.storeRead;
    final s = await store.startPracticeCase(c);
    if (!mounted) return;
    await openSession(context, s);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final pc = store.practiceCoach;
    final ai = store.coachServer.isSet && !_offline;
    if (!_started) {
      _started = true;
      if (widget.initialMessage != null) {
        Future.microtask(() => _send(widget.initialMessage));
      } else if (pc.turns.isEmpty) {
        Future.microtask(_ask);
      } else {
        _scrollToEnd();
      }
    }
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Practice coach'),
        actions: [
          IconButton(
            tooltip: 'New conversation',
            icon: const Icon(Icons.refresh),
            onPressed: _busy
                ? null
                : () async {
                    await store.clearPracticeChat();
                    await _ask();
                  },
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.all(16),
                  children: [
                    _Intro(ai: ai),
                    if (pc.plan != null)
                      _SavedPlanCard(
                          plan: pc.plan!,
                          onOpen: _openStep,
                          onToggle: store.togglePlanStep,
                          onClear: () => store.savePracticePlan(null)),
                    if (pc.cases.isNotEmpty)
                      _CasesCard(
                          cases: pc.cases,
                          sessions: store.sessions,
                          onStart: _startCase),
                    for (final turn in pc.turns) ...[
                      _Bubble(turn: turn),
                      if (turn.fromCoach && turn.looked.isNotEmpty)
                        _Looked(turn.looked),
                      for (final (i, a) in turn.actions.indexed)
                        _ActionCard(
                          action: a,
                          practiceCase: a.type == 'practice_case'
                              ? PracticeCase.fromAction(a.caseData,
                                  id: 'case_${turn.at.microsecondsSinceEpoch}_$i',
                                  at: turn.at,
                                  ai: turn.ai)
                              : null,
                          caseSaved: (id) => pc.cases.any((c) => c.id == id),
                          onStartCase: _startCase,
                          onSaveCase: store.savePracticeCase,
                          saved: pc.plan != null &&
                              pc.plan!.title == a.title &&
                              pc.plan!.steps.length == a.steps.length,
                          onOpen: _openStep,
                          onSave: () => store.savePracticePlan(SavedPlan(
                              title: a.title,
                              summary: a.summary,
                              steps: a.steps,
                              savedAt: DateTime.now())),
                        ),
                    ],
                    if (_busy)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(children: [
                          const SizedBox(
                              width: 18,
                              height: 18,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2)),
                          const SizedBox(width: 12),
                          Text(ai
                              ? 'The coach is looking at your data…'
                              : 'The coach is thinking…'),
                        ]),
                      ),
                    if (_error != null)
                      Card(
                        color: t.colorScheme.errorContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_error!.message),
                              const SizedBox(height: 8),
                              Wrap(spacing: 8, children: [
                                OutlinedButton(
                                    onPressed: _ask,
                                    child: const Text('Try again')),
                                if (!_offline && _error!.offlineHelps)
                                  TextButton(
                                      onPressed: () {
                                        setState(() => _offline = true);
                                        _ask();
                                      },
                                      child: const Text(
                                          'Continue with the offline coach')),
                              ]),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              _composer(t),
            ],
          ),
        ),
      ),
    );
  }

  Widget _composer(ThemeData t) {
    const quick = [
      (Icons.event_note_outlined, 'Plan my practice for this week'),
      (Icons.track_changes, 'Drill me on my weakest concept'),
      (Icons.explore_outlined, 'Which simulation should I do next?'),
      (Icons.query_stats, 'Explain my last attempt'),
      (Icons.auto_awesome_outlined, 'Give me a new practice case'),
      (Icons.work_outline, 'What should I work on before interviews?'),
    ];
    return Material(
      color: t.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final (icon, q) in quick)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      avatar: Icon(icon, size: 18, color: t.colorScheme.primary),
                      label: Text(q),
                      labelStyle: t.textTheme.labelLarge?.copyWith(
                          color: t.colorScheme.primary,
                          fontWeight: FontWeight.w600),
                      backgroundColor: t.colorScheme.surface,
                      side: BorderSide(
                          color: t.colorScheme.primary.withValues(alpha: 0.6),
                          width: 1.2),
                      shape: const StadiumBorder(),
                      onPressed: _busy ? null : () => _send(q),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    minLines: 1,
                    maxLines: 6,
                    maxLength: 3000,
                    decoration: InputDecoration(
                      hintText: _listening
                          ? 'Listening… speak, then check the transcript'
                          : 'Ask your practice coach… (or tap the mic)',
                      border: const OutlineInputBorder(),
                      counterText: '',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: _listening ? 'Stop listening' : 'Speak your answer',
                  isSelected: _listening,
                  icon: const Icon(Icons.mic_none),
                  selectedIcon: const Icon(Icons.stop),
                  onPressed: _busy ? null : _toggleMic,
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Send',
                  icon: const Icon(Icons.send),
                  onPressed: _busy ? null : () => _send(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro({required this.ai});
  final bool ai;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(spacing: 6, runSpacing: 4, children: [
            Pill(ai ? 'AI agent (Claude)' : 'Offline coach',
                icon: ai ? Icons.auto_awesome : Icons.cloud_off),
            const SimulatedBadge(),
          ]),
          const SizedBox(height: 8),
          const Text(
              'Your practice coach looks across all your simulations, '
              'reflections and interview scores, finds what to work on, '
              'builds a practice plan, drills you on weak concepts and '
              'points you to the next simulation. It suggests; you decide.'),
          const SizedBox(height: 4),
          Text(
              ai
                  ? 'The AI coach can make mistakes. Your progress and attempt '
                      'records are sent to the coach server to generate '
                      'replies. Figures come from the simulation engines.'
                  : 'The offline coach follows fixed rules. Connect the AI '
                      'coach in Settings for an agent that reads your '
                      'attempts.',
              style: t.textTheme.bodySmall
                  ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.turn});
  final AgentTurn turn;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final coach = turn.fromCoach;
    // The offline coach tags drill questions for itself; hide the tag.
    final text =
        turn.text.replaceAll(RegExp(r'\n?\[concept:[^\]]+\]'), '').trim();
    if (text.isEmpty) return const SizedBox.shrink();
    return Align(
      alignment: coach ? Alignment.centerLeft : Alignment.centerRight,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 5),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: coach ? c.surfaceContainerHigh : c.primaryContainer,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(14),
              topRight: const Radius.circular(14),
              bottomLeft: Radius.circular(coach ? 2 : 14),
              bottomRight: Radius.circular(coach ? 14 : 2),
            ),
          ),
          child: Semantics(
            label: coach ? 'Coach' : 'You',
            child: SelectableText(text,
                style: TextStyle(
                    color: coach ? c.onSurface : c.onPrimaryContainer)),
          ),
        ),
      ),
    );
  }
}

/// Shows which of the student's data the agent looked at.
class _Looked extends StatelessWidget {
  const _Looked(this.tools);
  final List<String> tools;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final labels = tools.map((x) => _toolLabels[x] ?? x).toSet().toList();
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 4),
      child: Row(children: [
        Icon(Icons.manage_search,
            size: 16, color: t.colorScheme.onSurfaceVariant),
        const SizedBox(width: 6),
        Expanded(
          child: Text('Checked ${labels.join(', ')}',
              style: t.textTheme.bodySmall
                  ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        ),
      ]),
    );
  }
}

String _stepTitle(PlanStep s) {
  final label = _stepLabels[s.kind] ?? s.kind;
  final what = switch (s.kind) {
    'simulation' when s.scenarioId != null => scenarioById(s.scenarioId!).title,
    'drill' when s.conceptId != null =>
      conceptById(s.conceptId!)?.name ?? s.conceptId!,
    _ => '',
  };
  return what.isEmpty ? label : '$label: $what';
}

class _ActionCard extends StatelessWidget {
  const _ActionCard(
      {required this.action,
      required this.saved,
      required this.onOpen,
      required this.onSave,
      this.practiceCase,
      required this.caseSaved,
      required this.onStartCase,
      required this.onSaveCase});
  final AgentAction action;
  final bool saved;
  final void Function(PlanStep) onOpen;
  final VoidCallback onSave;
  final PracticeCase? practiceCase;
  final bool Function(String id) caseSaved;
  final Future<void> Function(PracticeCase) onStartCase;
  final Future<void> Function(PracticeCase) onSaveCase;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    switch (action.type) {
      case 'plan':
        return SectionCard(
          title: action.title,
          subtitle: action.summary,
          trailing: const Pill('Plan', icon: Icons.checklist),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, s) in action.steps.indexed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: CircleAvatar(radius: 13, child: Text('${i + 1}')),
                  title: Text(_stepTitle(s)),
                  subtitle: s.why.isEmpty ? null : Text(s.why),
                  trailing: IconButton(
                    tooltip: 'Open',
                    icon: Icon(_stepIcons[s.kind] ?? Icons.chevron_right),
                    onPressed: () => onOpen(s),
                  ),
                ),
              const SizedBox(height: 4),
              saved
                  ? const Pill('Saved to your plan', icon: Icons.check)
                  : FilledButton.tonalIcon(
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: const Text('Save this plan'),
                      onPressed: onSave,
                    ),
            ],
          ),
        );
      case 'practice_case':
        final c = practiceCase;
        if (c == null || !engines.containsKey(c.scenarioId)) {
          return const SizedBox.shrink();
        }
        return _CaseCard(
          practiceCase: c,
          saved: caseSaved(c.id),
          onStart: () => onStartCase(c),
          onSave: () => onSaveCase(c),
        );
      case 'open_simulation':
        final id = action.scenarioId;
        if (id == null) return const SizedBox.shrink();
        final info = scenarioById(id);
        return Card(
          child: ListTile(
            leading: const Icon(Icons.play_circle_outline),
            title: Text(info.title),
            subtitle: Text(action.reason.isEmpty
                ? '${info.difficulty} · ${info.durationLabel}'
                : action.reason),
            trailing: FilledButton(
              onPressed: () =>
                  onOpen(PlanStep(kind: 'simulation', scenarioId: id)),
              child: const Text('Open'),
            ),
          ),
        );
      case 'drill_score':
        final name = action.conceptId == null
            ? 'Drill'
            : conceptById(action.conceptId!)?.name ?? action.conceptId!;
        return Card(
          color: t.colorScheme.secondaryContainer,
          child: ListTile(
            leading: const Icon(Icons.fitness_center),
            title: Text('Drill score · $name · ${action.score}/5'),
            subtitle: action.feedback.isEmpty
                ? null
                : Text(action.feedback),
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _SavedPlanCard extends StatelessWidget {
  const _SavedPlanCard(
      {required this.plan,
      required this.onOpen,
      required this.onToggle,
      required this.onClear});
  final SavedPlan plan;
  final void Function(PlanStep) onOpen;
  final Future<void> Function(int) onToggle;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final done = plan.done.length;
    return SectionCard(
      title: 'My plan: ${plan.title}',
      subtitle: 'Saved ${formatDate(plan.savedAt)} · $done of '
          '${plan.steps.length} done',
      trailing: IconButton(
        tooltip: 'Remove plan',
        icon: const Icon(Icons.close),
        onPressed: onClear,
      ),
      child: Column(
        children: [
          for (final (i, s) in plan.steps.indexed)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              value: plan.done.contains(i),
              onChanged: (_) => onToggle(i),
              title: Text(_stepTitle(s)),
              subtitle: s.why.isEmpty ? null : Text(s.why),
              secondary: IconButton(
                tooltip: 'Open',
                icon: Icon(_stepIcons[s.kind] ?? Icons.chevron_right),
                onPressed: () => onOpen(s),
              ),
            ),
        ],
      ),
    );
  }
}

/// A practice case the coach wrote, with buttons to start or save it.
class _CaseCard extends StatelessWidget {
  const _CaseCard(
      {required this.practiceCase,
      required this.saved,
      required this.onStart,
      required this.onSave});
  final PracticeCase practiceCase;
  final bool saved;
  final VoidCallback onStart;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final c = practiceCase;
    final t = Theme.of(context);
    final base = scenarioById(c.scenarioId);
    final concept = c.conceptId == null ? null : conceptById(c.conceptId!);
    return SectionCard(
      title: c.title,
      subtitle: [c.company, if (c.market.isNotEmpty) c.market].join(' · '),
      trailing: Pill('New case', icon: Icons.auto_awesome_outlined),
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
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, children: [
            Pill('Runs on ${base.title}', icon: Icons.memory),
            Pill(c.difficulty.label, icon: Icons.trending_up),
            if (concept != null) Pill(concept.name, icon: Icons.lightbulb_outline),
          ]),
          const SizedBox(height: 6),
          Text(
              '${c.difficulty.explanation} The simulation engine calculates '
              'every number, with a fresh random draw.',
              style: t.textTheme.bodySmall
                  ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
          if (c.reason.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(c.reason, style: t.textTheme.bodySmall),
          ],
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              icon: const Icon(Icons.play_arrow),
              label: const Text('Start this case'),
              onPressed: onStart,
            ),
            saved
                ? const Pill('Saved to your cases', icon: Icons.check)
                : OutlinedButton.icon(
                    icon: const Icon(Icons.bookmark_add_outlined),
                    label: const Text('Save for later'),
                    onPressed: onSave,
                  ),
          ]),
        ],
      ),
    );
  }
}

/// The student's saved practice cases, newest first.
class _CasesCard extends StatelessWidget {
  const _CasesCard(
      {required this.cases, required this.sessions, required this.onStart});
  final List<PracticeCase> cases;
  final List<SimSession> sessions;
  final Future<void> Function(PracticeCase) onStart;

  @override
  Widget build(BuildContext context) {
    final list = cases.reversed.where((c) => engines.containsKey(c.scenarioId)).take(6);
    return SectionCard(
      title: 'Your practice cases',
      subtitle: 'Cases your coach wrote on top of the simulations.',
      child: Column(children: [
        for (final c in list)
          Builder(builder: (context) {
            final mine = sessions.where((s) => s.caseId == c.id).toList();
            final done =
                mine.where((s) => s.status == SessionStatus.completed).length;
            return ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.auto_awesome_outlined),
              title: Text(c.title),
              subtitle: Text('${c.difficulty.label} · '
                  '${scenarioById(c.scenarioId).title}'
                  '${done > 0 ? ' · finished $done×' : mine.isNotEmpty ? ' · in progress' : ''}'),
              trailing: TextButton(
                onPressed: () => onStart(c),
                child: Text(mine.isEmpty ? 'Start' : 'Play again'),
              ),
            );
          }),
      ]),
    );
  }
}
