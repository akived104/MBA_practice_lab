import 'package:flutter/foundation.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../content/catalog.dart';
import '../../data/app_store.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../engine/engine.dart';
import '../../engine/registry.dart';
import '../store_scope.dart';
import '../widgets/common.dart';
import '../widgets/trend_chart.dart';
import 'round_result_screen.dart';

/// Simulation workspace (Module D): brief, dashboard, decision controls,
/// evidence room and decision journal.
class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({super.key, required this.sessionId});
  final String sessionId;

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen>
    with TickerProviderStateMixin {
  late Decisions _decisions;
  late JournalEntry _journal;
  bool _init = false;
  bool _submitting = false;
  AppStore? _store;
  Timer? _saveTimer;
  Timer? _clock;
  DateTime _now = DateTime.now();
  late final TabController _narrowTabs = TabController(length: 5, vsync: this);
  late final TabController _rightTabs = TabController(length: 2, vsync: this);
  late final TabController _leftTabs = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _flushDraft();
    _saveTimer?.cancel();
    _clock?.cancel();
    _narrowTabs.dispose();
    _rightTabs.dispose();
    _leftTabs.dispose();
    super.dispose();
  }

  void _initFrom(SimSession s) {
    if (_init) return;
    _init = true;
    final engine = engineFor(s.scenarioId);
    _decisions = s.draftDecisions.isNotEmpty
        ? Map.of(s.draftDecisions)
        : engine.defaultDecisions(s.currentState, s.nextRound, s.conditions);
    // Fill any decision added for this round (e.g. an event-specific one).
    for (final spec
        in engine.decisionSpecs(s.currentState, s.nextRound, s.conditions)) {
      _decisions.putIfAbsent(spec.id, () => spec.defaultValue);
    }
    _journal = s.draftJournal;
    if (s.roundTimeLimitMinutes != null) {
      _clock = Timer.periodic(const Duration(seconds: 1),
          (_) => mounted ? setState(() => _now = DateTime.now()) : null);
    }
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), _flushDraft);
  }

  void _flushDraft() {
    if (!_init) return;
    _store?.saveDraft(widget.sessionId,
        decisions: _decisions, journal: _journal);
  }

  void _setDecision(String id, Object value) {
    setState(() => _decisions[id] = value);
    _scheduleSave();
  }

  void _setJournal(JournalEntry j) {
    setState(() => _journal = j);
    _scheduleSave();
  }

  Future<void> _submit(SimSession s) async {
    final store = context.storeRead;
    final engine = engineFor(s.scenarioId);
    final round = s.nextRound;
    final blocker = store.submissionBlocker(s);
    if (blocker != null) {
      showMessage(context, blocker, error: true);
      return;
    }
    final issues =
        engine.validate(s.currentState, _decisions, round, s.conditions);
    final errors = issues.where((i) => i.isError).toList();
    if (errors.isNotEmpty) {
      _goTo(decisions: true);
      showMessage(context, errors.first.message, error: true);
      return;
    }
    final missing = _journal.missingFields();
    if (missing.isNotEmpty) {
      _goTo(journal: true);
      showMessage(context,
          'Before you lock this decision, complete your journal: '
          '${missing.join(', ')}.',
          error: true);
      return;
    }
    final specs =
        engine.decisionSpecs(s.currentState, round, s.conditions);
    final summary = specs
        .map((sp) => '• ${sp.label}: ${formatDecision(sp, _decisions[sp.id])}')
        .join('\n');
    final warnings = issues.where((i) => !i.isError).map((i) => '⚠ ${i.message}');
    final ok = await confirm(
      context,
      title: 'Lock ${engine.roundUnit.toLowerCase()} $round decisions?',
      message: '$summary\n\n'
          '${warnings.isNotEmpty ? '${warnings.join('\n')}\n\n' : ''}'
          'Once locked, decisions for this ${engine.roundUnit.toLowerCase()} '
          'cannot be changed.',
      confirmLabel: 'Lock and run',
    );
    if (!ok || !mounted) return;
    setState(() => _submitting = true);
    _saveTimer?.cancel();
    final record = await guarded(
        context,
        () => store.submitRound(
            sessionId: s.id,
            round: round,
            decisions: _decisions,
            journal: _journal));
    if (!mounted) return;
    setState(() => _submitting = false);
    if (record != null) {
      _init = false; // drafts were consumed by the submission
      Navigator.of(context).pushReplacement(MaterialPageRoute(
          builder: (_) =>
              RoundResultScreen(sessionId: s.id, round: record.round)));
    }
  }

  bool get _wide => MediaQuery.sizeOf(context).width >= 1100;

  void _goTo({bool decisions = false, bool journal = false}) {
    if (_wide) {
      _rightTabs.animateTo(journal ? 1 : 0);
    } else {
      _narrowTabs.animateTo(journal ? 4 : 2);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    _store = store;
    final s = store.session(widget.sessionId);
    if (s == null) {
      return const Scaffold(body: Center(child: Text('Session not found')));
    }
    _initFrom(s);
    final engine = engineFor(s.scenarioId);
    final info = scenarioById(s.scenarioId);
    final round = s.nextRound;
    final brief = store.briefFor(s, s.currentState, round);
    final blocker = store.submissionBlocker(s);
    final deadline = store.roundDeadline(s);
    final prefs = store.profile?.accessibility ?? const AccessibilityPrefs();

    final briefPanel = _BriefPanel(
        info: info, engine: engine, brief: brief, session: s, round: round);
    final dashboard = _DashboardPanel(
        engine: engine, session: s, preferTables: prefs.preferTables);
    final controls = _DecisionPanel(
      engine: engine,
      state: s.currentState,
      round: round,
      conditions: s.conditions,
      decisions: _decisions,
      onChanged: _setDecision,
    );
    final evidence = _EvidencePanel(
      brief: brief,
      used: _journal.informationUsed,
      onToggle: (id, v) {
        final list = [..._journal.informationUsed];
        v ? list.add(id) : list.remove(id);
        _setJournal(_journal.copyWith(informationUsed: list.toSet().toList()));
      },
    );
    final journal = _JournalPanel(
      key: ValueKey('journal-$round'),
      engine: engine,
      brief: brief,
      journal: _journal,
      onChanged: _setJournal,
    );

    final header = _RoundHeader(
      engine: engine,
      round: round,
      title: brief.title,
      deadline: deadline,
      now: _now,
      blocker: blocker,
    );

    final journalNote = Expanded(
      child: Text(
        _journal.isComplete
            ? 'Journal complete · draft saved automatically'
            : 'Journal: ${_journal.missingFields().length} item(s) to '
                'complete · draft saved automatically',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
    final lockButton = FilledButton.icon(
      onPressed: _submitting || blocker != null ? null : () => _submit(s),
      icon: _submitting
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.lock_outline),
      label: const Text('Review and lock'),
    );
    // On the web the hosting provider's badge can sit over the bottom-right
    // corner, so the button goes on the left there.
    final submitBar = SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: kIsWeb
              ? [lockButton, const SizedBox(width: 16), journalNote]
              : [journalNote, const SizedBox(width: 8), lockButton],
        ),
      ),
    );

    return PopScope(
      onPopInvokedWithResult: (_, _) => _flushDraft(),
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.enter, control: true): () =>
              _submit(s),
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(info.title),
            actions: const [
              Padding(
                padding: EdgeInsets.only(right: 12),
                child: Center(child: SimulatedBadge()),
              ),
            ],
            bottom: _wide
                ? PreferredSize(
                    preferredSize: const Size.fromHeight(64), child: header)
                : PreferredSize(
                    preferredSize: const Size.fromHeight(64 + 48),
                    child: Column(children: [
                      header,
                      TabBar(
                        controller: _narrowTabs,
                        isScrollable: true,
                        tabs: const [
                          Tab(text: 'Brief'),
                          Tab(text: 'Dashboard'),
                          Tab(text: 'Decisions'),
                          Tab(text: 'Evidence'),
                          Tab(text: 'Journal'),
                        ],
                      ),
                    ]),
                  ),
          ),
          body: Column(children: [
            _KpiStrip(engine: engine, session: s),
            Expanded(child: _wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(children: [
                        TabBar(controller: _leftTabs, tabs: const [
                          Tab(text: 'Brief'),
                          Tab(text: 'Dashboard'),
                          Tab(text: 'Evidence room'),
                        ]),
                        Expanded(
                          child: TabBarView(
                              controller: _leftTabs,
                              children: [briefPanel, dashboard, evidence]),
                        ),
                      ]),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(
                      flex: 4,
                      child: Column(children: [
                        TabBar(controller: _rightTabs, tabs: const [
                          Tab(text: 'Decisions'),
                          Tab(text: 'Decision journal'),
                        ]),
                        Expanded(
                          child: TabBarView(
                              controller: _rightTabs,
                              children: [controls, journal]),
                        ),
                      ]),
                    ),
                  ],
                )
              : TabBarView(
                  controller: _narrowTabs,
                  children: [briefPanel, dashboard, controls, evidence, journal],
                )),
          ]),
          bottomNavigationBar: submitBar,
        ),
      ),
    );
  }
}

class _RoundHeader extends StatelessWidget {
  const _RoundHeader({
    required this.engine,
    required this.round,
    required this.title,
    required this.deadline,
    required this.now,
    required this.blocker,
  });
  final ScenarioEngine engine;
  final int round;
  final String title;
  final DateTime? deadline;
  final DateTime now;
  final String? blocker;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    String? clock;
    var late = false;
    if (deadline != null) {
      final left = deadline!.difference(now);
      late = left.isNegative;
      final d = left.abs();
      clock =
          '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
    }
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      color: blocker != null
          ? t.colorScheme.errorContainer
          : t.colorScheme.surfaceContainerHigh,
      child: Row(
        children: [
          Semantics(
            label: '${engine.roundUnit} $round of ${engine.roundCount}',
            child: CircleAvatar(
              radius: 18,
              child: Text('$round', style: t.textTheme.titleMedium),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${engine.roundUnit} $round of ${engine.roundCount}',
                    style: t.textTheme.labelMedium),
                Text(blocker ?? title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.textTheme.titleSmall),
              ],
            ),
          ),
          if (clock != null)
            Semantics(
              label: late
                  ? 'Round deadline passed $clock ago'
                  : 'Time left in round $clock',
              child: Pill(late ? 'Deadline passed ($clock)' : '$clock left',
                  icon: Icons.timer_outlined,
                  color: late ? t.colorScheme.errorContainer : null),
            ),
        ],
      ),
    );
  }
}

class _BriefPanel extends StatelessWidget {
  const _BriefPanel({
    required this.info,
    required this.engine,
    required this.brief,
    required this.session,
    required this.round,
  });
  final ScenarioInfo info;
  final ScenarioEngine engine;
  final RoundBrief brief;
  final SimSession session;
  final int round;

  @override
  Widget build(BuildContext context) {
    final last = session.rounds.isEmpty ? null : session.rounds.last;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          title: brief.title,
          subtitle: '${engine.roundUnit} $round',
          child: Text(brief.situation),
        ),
        if (brief.headlines.isNotEmpty) _NewsTicker(headlines: brief.headlines),
        if (brief.messages.isNotEmpty) InboxCard(messages: brief.messages),
        if (last?.post != null)
          SectionCard(
            title: 'Your note from last ${engine.roundUnit.toLowerCase()}',
            child: Text('Next adjustment: ${last!.post!.nextAdjustment}'),
          ),
        SectionCard(
          title: 'Your plan',
          child: Column(children: [
            InfoRow('Objective', session.plan.objective),
            InfoRow('Assumptions', session.plan.assumptions),
            InfoRow('Strategy', session.plan.strategy),
          ]),
        ),
        SectionCard(
          title: 'Role and context',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${info.role} — ${context.store.caseTextFor(session, info.context)}'),
              const SizedBox(height: 8),
              BulletList(info.objectives),
            ],
          ),
        ),
        ExpansionTile(
          title: const Text('Model rules and assumptions'),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: BulletList(engine.assumptions),
            ),
          ],
        ),
        ExpansionTile(
          title: Text(
              'Order of events in each ${engine.roundUnit.toLowerCase()}'),
          children: [
            for (var i = 0; i < engine.orderOfEvents.length; i++)
              ListTile(
                dense: true,
                leading: Text('${i + 1}'),
                title: Text(engine.orderOfEvents[i]),
              ),
          ],
        ),
      ],
    );
  }
}

/// The headline numbers, always in view while deciding, with the change
/// since the last round.
class _KpiStrip extends StatelessWidget {
  const _KpiStrip({required this.engine, required this.session});
  final ScenarioEngine engine;
  final SimSession session;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final current = session.rounds.isEmpty
        ? engine.openingMetrics(session.initialState)
        : session.rounds.last.result.metrics;
    final previous = session.rounds.isEmpty
        ? null
        : session.rounds.length == 1
            ? engine.openingMetrics(session.initialState)
            : session.rounds[session.rounds.length - 2].result.metrics;
    final headline = engine.metrics.where((m) => m.headline).toList();
    if (headline.isEmpty) return const SizedBox.shrink();
    return Container(
      color: t.colorScheme.surfaceContainerLow,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final m in headline)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: _KpiChip(
                    def: m, value: current[m.key] ?? 0, previous: previous?[m.key]),
              ),
          ],
        ),
      ),
    );
  }
}

class _KpiChip extends StatelessWidget {
  const _KpiChip({required this.def, required this.value, this.previous});
  final MetricDef def;
  final double value;
  final double? previous;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final delta = previous == null ? null : value - previous!;
    final moved = delta != null && delta.abs() > 1e-9;
    final good = moved && (delta > 0) == def.higherIsBetter;
    final pct = moved && previous!.abs() > 1e-9
        ? '${(delta / previous!.abs() * 100).abs().toStringAsFixed(0)}%'
        : null;
    final colour = !moved
        ? t.colorScheme.onSurfaceVariant
        : good
            ? Colors.green.shade700
            : t.colorScheme.error;
    return Semantics(
      label: '${def.label}: ${formatMetric(def.format, value)}'
          '${moved ? ', ${delta > 0 ? 'up' : 'down'}${pct != null ? ' $pct' : ''} since last round' : ''}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
        decoration: BoxDecoration(
          color: t.colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: t.colorScheme.outlineVariant),
          boxShadow: [
            BoxShadow(
                color: moved ? colour : t.colorScheme.primary,
                offset: const Offset(-4, 0),
                spreadRadius: -1),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(def.label,
                style: t.textTheme.labelSmall
                    ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(formatMetric(def.format, value),
                    style: t.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
                if (moved) ...[
                  const SizedBox(width: 6),
                  Icon(delta > 0 ? Icons.arrow_upward : Icons.arrow_downward,
                      size: 14, color: colour),
                  if (pct != null)
                    Text(pct,
                        style: t.textTheme.labelSmall?.copyWith(
                            color: colour, fontWeight: FontWeight.w700)),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DashboardPanel extends StatelessWidget {
  const _DashboardPanel({
    required this.engine,
    required this.session,
    required this.preferTables,
  });
  final ScenarioEngine engine;
  final SimSession session;
  final bool preferTables;

  @override
  Widget build(BuildContext context) {
    final opening = engine.openingMetrics(session.initialState);
    final history = <(String, Map<String, double>)>[
      ('Start', opening),
      for (final r in session.rounds)
        ('${engine.roundUnit[0]}${r.round}', r.result.metrics),
    ];
    final current = history.last.$2;
    final previous = history.length > 1 ? history[history.length - 2].$2 : null;
    final headline = engine.metrics.where((m) => m.headline).toList();
    final t = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
            session.rounds.isEmpty
                ? 'Starting position'
                : 'After ${engine.roundUnit.toLowerCase()} ${session.rounds.length}',
            style: t.textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final m in headline)
              MetricTile(
                def: m,
                value: current[m.key] ?? 0,
                previous: previous?[m.key],
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (history.length > 1)
          for (final m in headline.take(3))
            SectionCard(
              child: TrendChart(
                title: m.label,
                format: m.format,
                preferTable: preferTables,
                points: [for (final h in history) (h.$1, h.$2[m.key] ?? 0)],
              ),
            )
        else
          Text('Trends appear after your first '
              '${engine.roundUnit.toLowerCase()}.'),
        SectionCard(
          title: 'All indicators',
          child: DataTableView([
            ['Indicator', for (final h in history) h.$1],
            for (final m in engine.metrics)
              [
                m.label,
                for (final h in history) formatMetric(m.format, h.$2[m.key] ?? 0)
              ],
          ]),
        ),
      ],
    );
  }
}

class MetricTile extends StatelessWidget {
  const MetricTile(
      {super.key, required this.def, required this.value, this.previous});
  final MetricDef def;
  final double value;
  final double? previous;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final delta = previous == null ? null : value - previous!;
    final good = delta == null || delta.abs() < 1e-9
        ? null
        : (delta > 0) == def.higherIsBetter;
    final deltaText = delta == null || delta.abs() < 1e-9
        ? null
        : formatSigned(delta, (v) => formatMetric(def.format, v));
    return Semantics(
      label: '${def.label}: ${formatMetric(def.format, value)}'
          '${deltaText != null ? ', change $deltaText' : ''}',
      excludeSemantics: true,
      child: Container(
        width: 168,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: t.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: t.colorScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(def.label,
                style: t.textTheme.labelMedium
                    ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 4),
            Text(formatMetric(def.format, value),
                style: t.textTheme.titleLarge),
            if (deltaText != null)
              Row(
                children: [
                  Icon(delta! > 0 ? Icons.arrow_upward : Icons.arrow_downward,
                      size: 14,
                      color: good == true
                          ? Colors.green.shade700
                          : t.colorScheme.error),
                  const SizedBox(width: 2),
                  Flexible(
                    child: Text(deltaText,
                        style: t.textTheme.labelSmall,
                        overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _DecisionPanel extends StatelessWidget {
  const _DecisionPanel({
    required this.engine,
    required this.state,
    required this.round,
    required this.conditions,
    required this.decisions,
    required this.onChanged,
  });
  final ScenarioEngine engine;
  final SimState state;
  final int round;
  final String conditions;
  final Decisions decisions;
  final void Function(String, Object) onChanged;

  @override
  Widget build(BuildContext context) {
    final specs = engine.decisionSpecs(state, round, conditions);
    final issues = engine.validate(state, decisions, round, conditions);
    final general = issues.where((i) => i.field == null).toList();
    final t = Theme.of(context);
    final groups = <String, List<DecisionSpec>>{};
    for (final spec in specs) {
      groups.putIfAbsent(spec.group, () => []).add(spec);
    }
    Widget control(DecisionSpec spec) => DecisionControl(
          spec: spec,
          value: decisions[spec.id],
          issues: issues.where((i) => i.field == spec.id).toList(),
          onChanged: (v) => onChanged(spec.id, v),
        );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final g in groups.entries)
          if (g.key.isEmpty)
            for (final spec in g.value) SectionCard(child: control(spec))
          else
            SectionCard(
              title: g.key,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < g.value.length; i++) ...[
                    if (i > 0) const Divider(height: 28),
                    control(g.value[i]),
                  ],
                ],
              ),
            ),
        for (final i in general)
          Card(
            color: i.isError
                ? t.colorScheme.errorContainer
                : t.colorScheme.secondaryContainer,
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: Icon(i.isError ? Icons.error_outline : Icons.info_outline),
              title: Text(i.message),
            ),
          ),
      ],
    );
  }
}

class DecisionControl extends StatefulWidget {
  const DecisionControl({
    super.key,
    required this.spec,
    required this.value,
    required this.issues,
    required this.onChanged,
  });
  final DecisionSpec spec;
  final Object? value;
  final List<ValidationIssue> issues;
  final ValueChanged<Object> onChanged;

  @override
  State<DecisionControl> createState() => _DecisionControlState();
}

class _DecisionControlState extends State<DecisionControl> {
  late final TextEditingController _text = TextEditingController();
  final _focus = FocusNode();

  double get _scale => switch (widget.spec.format) {
        MetricFormat.lakh => lakh,
        MetricFormat.crore => crore,
        _ => 1,
      };

  @override
  void initState() {
    super.initState();
    _syncText();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commitText();
    });
  }

  @override
  void didUpdateWidget(covariant DecisionControl old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus) _syncText();
  }

  void _syncText() {
    final v = widget.value is num ? (widget.value as num).toDouble() : 0.0;
    final shown = v / _scale;
    _text.text = shown == shown.roundToDouble()
        ? shown.toStringAsFixed(0)
        : shown.toStringAsFixed(2);
  }

  void _commitText() {
    final parsed = double.tryParse(_text.text.replaceAll(',', '').trim());
    if (parsed == null) {
      _syncText();
      return;
    }
    final spec = widget.spec;
    var v = (parsed * _scale).clamp(spec.min, spec.max).toDouble();
    if (spec.step > 0 && spec.format == MetricFormat.units) {
      v = v.roundToDouble();
    }
    widget.onChanged(v);
    _syncText();
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spec = widget.spec;
    final t = Theme.of(context);
    Widget control;
    switch (spec.kind) {
      case DecisionKind.slider:
        final v = (widget.value is num ? (widget.value as num).toDouble() : spec.min)
            .clamp(spec.min, spec.max <= spec.min ? spec.min : spec.max)
            .toDouble();
        final disabled = spec.max <= spec.min;
        final divisions = disabled
            ? null
            : ((spec.max - spec.min) / spec.step).round().clamp(1, 1000);
        control = Row(
          children: [
            Expanded(
              child: Slider(
                value: v,
                min: spec.min,
                max: disabled ? spec.min + 1 : spec.max,
                divisions: divisions,
                label: formatDecision(spec, v),
                semanticFormatterCallback: (x) => formatDecision(spec, x),
                onChanged: disabled
                    ? null
                    : (x) => widget.onChanged(
                        (spec.min + ((x - spec.min) / spec.step).round() * spec.step)
                            .clamp(spec.min, spec.max)
                            .toDouble()),
              ),
            ),
            SizedBox(
              width: 120,
              child: TextField(
                controller: _text,
                focusNode: _focus,
                enabled: !disabled,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                textAlign: TextAlign.end,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: spec.label,
                  floatingLabelBehavior: FloatingLabelBehavior.never,
                  suffixText: switch (spec.format) {
                    MetricFormat.lakh => 'lakh',
                    MetricFormat.crore => 'crore',
                    MetricFormat.units => 'units',
                    MetricFormat.rupees => '₹',
                    _ => spec.unit.isEmpty ? null : spec.unit.trim(),
                  },
                ),
                onSubmitted: (_) => _commitText(),
              ),
            ),
          ],
        );
      case DecisionKind.choice:
        control = SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [
              for (final o in spec.options)
                ButtonSegment(
                  value: o.value,
                  label: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(o.label),
                      if (o.detail.isNotEmpty)
                        Text(o.detail,
                            style: t.textTheme.labelSmall,
                            textAlign: TextAlign.center),
                    ],
                  ),
                ),
            ],
            selected: {
              (widget.value as String?) ?? spec.defaultValue as String
            },
            onSelectionChanged: (s) => widget.onChanged(s.first),
          ),
        );
      case DecisionKind.toggle:
        control = SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(widget.value == true ? 'Yes' : 'No'),
          value: widget.value == true,
          onChanged: (v) => widget.onChanged(v),
        );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(spec.label, style: t.textTheme.titleSmall)),
            if (spec.kind == DecisionKind.slider)
              Text(formatDecision(spec, widget.value),
                  style: t.textTheme.titleSmall
                      ?.copyWith(color: t.colorScheme.primary)),
          ],
        ),
        const SizedBox(height: 2),
        Text(spec.help, style: t.textTheme.bodySmall),
        const SizedBox(height: 8),
        control,
        for (final i in widget.issues)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Icon(i.isError ? Icons.error_outline : Icons.info_outline,
                    size: 16,
                    color: i.isError ? t.colorScheme.error : null),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(i.message,
                      style: TextStyle(
                          color: i.isError ? t.colorScheme.error : null)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _EvidencePanel extends StatelessWidget {
  const _EvidencePanel(
      {required this.brief, required this.used, required this.onToggle});
  final RoundBrief brief;
  final List<String> used;
  final void Function(String id, bool used) onToggle;

  IconData _icon(String type) => switch (type) {
        'Email' => Icons.mail_outline,
        'Financial statement' => Icons.account_balance_outlined,
        'Market information' => Icons.trending_up,
        'Customer data' => Icons.people_outline,
        _ => Icons.description_outlined,
      };

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Mark anything that influences your decision. It is '
            'recorded in your journal.'),
        const SizedBox(height: 8),
        if (brief.evidence.any((d) => d.code.isNotEmpty))
          _ErpReports(
            docs: brief.evidence.where((d) => d.code.isNotEmpty).toList(),
            used: used,
            onToggle: onToggle,
          ),
        for (final doc in brief.evidence.where((d) => d.code.isEmpty))
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ExpansionTile(
              shape: const Border(),
              leading: Icon(_icon(doc.type)),
              title: Text(doc.title),
              subtitle: Text(doc.type),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(doc.body),
                if (doc.table.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DataTableView(doc.table),
                ],
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: used.contains(doc.id),
                  title: const Text('This influenced my decision'),
                  onChanged: (v) => onToggle(doc.id, v ?? false),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _JournalPanel extends StatefulWidget {
  const _JournalPanel({
    super.key,
    required this.engine,
    required this.brief,
    required this.journal,
    required this.onChanged,
  });
  final ScenarioEngine engine;
  final RoundBrief brief;
  final JournalEntry journal;
  final ValueChanged<JournalEntry> onChanged;

  @override
  State<_JournalPanel> createState() => _JournalPanelState();
}

class _JournalPanelState extends State<_JournalPanel> {
  late final TextEditingController _prediction;

  MetricDef get _metric => widget.engine.metrics
      .firstWhere((m) => m.key == widget.engine.predictionMetric);
  double get _scale => switch (_metric.format) {
        MetricFormat.lakh => lakh,
        MetricFormat.crore => crore,
        _ => 1,
      };

  @override
  void initState() {
    super.initState();
    final p = widget.journal.predictedValue;
    _prediction = TextEditingController(
        text: p == null ? '' : (p / _scale).toStringAsFixed(_scale == 1 ? 0 : 1));
  }

  @override
  void dispose() {
    _prediction.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final j = widget.journal;
    final t = Theme.of(context);
    final unit = switch (_metric.format) {
      MetricFormat.lakh => '₹ lakh',
      MetricFormat.crore => '₹ crore',
      MetricFormat.units => 'units',
      MetricFormat.rupees => '₹',
      MetricFormat.score => 'out of 100',
      _ => '',
    };
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Short answers are fine — a sentence each.',
            style: t.textTheme.bodySmall),
        const SizedBox(height: 12),
        JournalField(
          label: '1. What are you trying to achieve?',
          initial: j.objective,
          maxLength: 300,
          onChanged: (v) => widget.onChanged(j.copyWith(objective: v)),
        ),
        Text('2. Which information influenced you?',
            style: t.textTheme.titleSmall),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final doc in widget.brief.evidence)
              FilterChip(
                label: Text(doc.title),
                selected: j.informationUsed.contains(doc.id),
                onSelected: (v) {
                  final list = [...j.informationUsed];
                  v ? list.add(doc.id) : list.remove(doc.id);
                  widget.onChanged(
                      j.copyWith(informationUsed: list.toSet().toList()));
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
        JournalField(
          label: 'Anything else you relied on (optional)',
          initial: j.informationNote,
          maxLength: 200,
          onChanged: (v) => widget.onChanged(j.copyWith(informationNote: v)),
        ),
        JournalField(
          label: '3. What assumptions are you making?',
          initial: j.assumptions,
          maxLength: 300,
          onChanged: (v) => widget.onChanged(j.copyWith(assumptions: v)),
        ),
        JournalField(
          label: '4. What alternative did you reject, and why?',
          initial: j.rejectedAlternative,
          maxLength: 300,
          onChanged: (v) =>
              widget.onChanged(j.copyWith(rejectedAlternative: v)),
        ),
        JournalField(
          label: '5. What do you expect to happen?',
          initial: j.expectation,
          maxLength: 300,
          onChanged: (v) => widget.onChanged(j.copyWith(expectation: v)),
        ),
        Text('6. What number do you predict?',
            style: t.textTheme.titleSmall),
        const SizedBox(height: 8),
        TextField(
          controller: _prediction,
          keyboardType: const TextInputType.numberWithOptions(
              decimal: true, signed: true),
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            labelText: '${_metric.label} at the end of this '
                '${widget.engine.roundUnit.toLowerCase()}',
            hintText: _scale == 1 ? 'e.g. 1200' : 'e.g. 12.5',
            suffixText: unit,
            helperText: 'Required. Numbers only. It is compared with the '
                'actual result after you lock in.',
            helperMaxLines: 2,
          ),
          onChanged: (v) {
            // Accept "₹12.5 L", "1,200 units" and similar.
            final cleaned = v.replaceAll(RegExp(r'[^0-9.\-]'), '');
            final parsed = double.tryParse(cleaned);
            widget.onChanged(parsed == null
                ? j.copyWith(clearPrediction: true)
                : j.copyWith(predictedValue: parsed * _scale));
          },
        ),
        const SizedBox(height: 16),
        Text('7. How confident are you? '
            '(${_confidenceLabel(j.confidence)})',
            style: t.textTheme.titleSmall),
        Slider(
          value: j.confidence.toDouble(),
          min: 1,
          max: 5,
          divisions: 4,
          label: _confidenceLabel(j.confidence),
          semanticFormatterCallback: (v) => _confidenceLabel(v.round()),
          onChanged: (v) => widget.onChanged(j.copyWith(confidence: v.round())),
        ),
      ],
    );
  }
}

String _confidenceLabel(int c) => const {
      1: 'Not confident',
      2: 'Slightly confident',
      3: 'Moderately confident',
      4: 'Confident',
      5: 'Very confident',
    }[c]!;

String confidenceLabel(int c) => _confidenceLabel(c);


/// Stakeholder messages shown as an inbox: unread state is local to the
/// round, urgent messages are flagged.
class InboxCard extends StatefulWidget {
  const InboxCard({super.key, required this.messages, this.title = 'Inbox'});
  final List<StakeholderMessage> messages;
  final String title;

  @override
  State<InboxCard> createState() => _InboxCardState();
}

class _InboxCardState extends State<InboxCard> {
  final _read = <int>{};

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final unread = widget.messages.length - _read.length;
    return SectionCard(
      title: widget.title,
      subtitle: unread > 0 ? '$unread unread' : 'All read',
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
      child: Column(
        children: [
          for (var i = 0; i < widget.messages.length; i++)
            _message(t, i, widget.messages[i]),
        ],
      ),
    );
  }

  Widget _message(ThemeData t, int i, StakeholderMessage m) {
    final isRead = _read.contains(i);
    final subject = m.subject.isNotEmpty
        ? m.subject
        : (m.text.length > 48 ? '${m.text.substring(0, 48)}…' : m.text);
    return ExpansionTile(
      shape: const Border(),
      tilePadding: const EdgeInsets.symmetric(horizontal: 8),
      childrenPadding: const EdgeInsets.fromLTRB(56, 0, 16, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      onExpansionChanged: (open) {
        if (open) setState(() => _read.add(i));
      },
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: m.urgent
            ? t.colorScheme.errorContainer
            : t.colorScheme.primaryContainer,
        child: Text(m.from.isEmpty ? '?' : m.from[0],
            style: TextStyle(
                color: m.urgent
                    ? t.colorScheme.onErrorContainer
                    : t.colorScheme.onPrimaryContainer)),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(subject,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: isRead
                    ? t.textTheme.bodyLarge
                    : t.textTheme.bodyLarge
                        ?.copyWith(fontWeight: FontWeight.w700)),
          ),
          if (m.urgent)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Pill('Urgent',
                  icon: Icons.priority_high,
                  color: t.colorScheme.errorContainer),
            ),
        ],
      ),
      subtitle: Text('${m.from} · ${m.role}', style: t.textTheme.bodySmall),
      children: [Text(m.text)],
    );
  }
}

class _NewsTicker extends StatelessWidget {
  const _NewsTicker({required this.headlines});
  final List<String> headlines;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      color: t.colorScheme.tertiaryContainer,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.newspaper,
                  size: 18, color: t.colorScheme.onTertiaryContainer),
              const SizedBox(width: 6),
              Text('Market news',
                  style: t.textTheme.labelLarge
                      ?.copyWith(color: t.colorScheme.onTertiaryContainer)),
            ]),
            const SizedBox(height: 6),
            for (final h in headlines)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('• $h',
                    style: t.textTheme.bodyMedium
                        ?.copyWith(color: t.colorScheme.onTertiaryContainer)),
              ),
          ],
        ),
      ),
    );
  }
}

/// ERP-style report browser: a row of report codes, one report open at a
/// time, laid out like a transaction screen.
class _ErpReports extends StatefulWidget {
  const _ErpReports(
      {required this.docs, required this.used, required this.onToggle});
  final List<EvidenceDoc> docs;
  final List<String> used;
  final void Function(String id, bool used) onToggle;

  @override
  State<_ErpReports> createState() => _ErpReportsState();
}

class _ErpReportsState extends State<_ErpReports> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final i = _index.clamp(0, widget.docs.length - 1);
    final doc = widget.docs[i];
    final mono = t.textTheme.labelLarge?.copyWith(
        fontFamily: 'monospace', fontWeight: FontWeight.w600);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: t.colorScheme.primary,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(children: [
              Icon(Icons.dns_outlined,
                  size: 18, color: t.colorScheme.onPrimary),
              const SizedBox(width: 8),
              Expanded(
                child: Text('ERP reports · simulated system',
                    style: t.textTheme.labelLarge
                        ?.copyWith(color: t.colorScheme.onPrimary)),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var k = 0; k < widget.docs.length; k++)
                  ChoiceChip(
                    label: Text(widget.docs[k].code, style: mono),
                    tooltip: widget.docs[k].title,
                    selected: k == i,
                    onSelected: (_) => setState(() => _index = k),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${doc.code}  ${doc.title}', style: mono),
                const SizedBox(height: 4),
                Text(doc.body, style: t.textTheme.bodySmall),
                if (doc.table.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DataTableView(doc.table),
                ],
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: widget.used.contains(doc.id),
                  title: const Text('This influenced my decision'),
                  onChanged: (v) => widget.onToggle(doc.id, v ?? false),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
