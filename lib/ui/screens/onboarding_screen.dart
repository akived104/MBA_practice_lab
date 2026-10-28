import 'package:flutter/material.dart';

import '../../content/catalog.dart';
import '../../data/models.dart';
import '../store_scope.dart';
import '../widgets/common.dart';

/// Light-touch onboarding (Module A). Only a name is required; everything
/// else is optional and can be completed later from Settings.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _step = 0;
  final _name = TextEditingController();
  final _institution = TextEditingController();
  final _goals = TextEditingController();
  UserRole _role = UserRole.student;
  String _stage = '';
  final Set<String> _subjects = {};
  final Set<String> _interests = {};
  AccessibilityPrefs _prefs = const AccessibilityPrefs();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_name.text.isEmpty) _name.text = context.storeRead.account?.name ?? '';
  }

  @override
  void dispose() {
    _name.dispose();
    _institution.dispose();
    _goals.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final store = context.storeRead;
    await store.saveProfile(UserProfile(
      name: _name.text.trim(),
      role: _role,
      institution: _institution.text.trim(),
      programStage: _stage,
      subjects: _subjects.toList(),
      careerInterests: _interests.toList(),
      goals: _goals.text.trim(),
      accessibility: _prefs,
      createdAt: DateTime.now(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final steps = [_welcome(t), _identity(t), _learning(t), _access(t)];
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                if (_step > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Semantics(
                      label: 'Step $_step of 3',
                      child: LinearProgressIndicator(value: _step / 3),
                    ),
                  ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(24),
                    children: [steps[_step]],
                  ),
                ),
                _footer(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _footer() {
    final canContinue = _step != 1 || _name.text.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          if (_step > 0)
            TextButton(
                onPressed: () => setState(() => _step--),
                child: const Text('Back')),
          const Spacer(),
          if (_step >= 2)
            TextButton(
              onPressed: _step == 3 ? _finish : () => setState(() => _step++),
              child: const Text('Skip'),
            ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: !canContinue
                ? null
                : () {
                    if (_step == 3) {
                      _finish();
                    } else {
                      setState(() => _step++);
                    }
                  },
            child: Text(_step == 0
                ? 'Get started'
                : _step == 3
                    ? 'Finish'
                    : 'Continue'),
          ),
        ],
      ),
    );
  }

  Widget _welcome(ThemeData t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Icon(Icons.insights, size: 56, color: t.colorScheme.primary),
        const SizedBox(height: 16),
        Text('MBA Practice Lab', style: t.textTheme.headlineMedium),
        const SizedBox(height: 8),
        Text('Practise the decisions behind your MBA subjects before facing '
            'them at work.',
            style: t.textTheme.titleMedium),
        const SizedBox(height: 24),
        const SectionCard(
          title: 'How it works',
          child: BulletList([
            'Take a managerial role in a fictional business.',
            'Inspect the evidence, record your reasoning, and make decisions.',
            'See the modeled consequences and how they connect to the '
                'concepts you study.',
            'Debrief, replay under the same or new conditions, and keep '
                'evidence of your learning.',
          ], icon: Icons.check_circle_outline),
        ),
        Text(
          'Simulations use simplified, stated teaching assumptions. They do '
          'not replace an MBA, certify managerial competence, or predict '
          'workplace performance.',
          style: t.textTheme.bodySmall
              ?.copyWith(color: t.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _identity(ThemeData t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('What should we call you?', style: t.textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text('Your name appears on your decision journal and portfolio. '
            'Nothing else is required to start.'),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          autofocus: true,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(labelText: 'Name'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 24),
        Text('I am using the lab as…', style: t.textTheme.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<UserRole>(
          segments: const [
            ButtonSegment(
                value: UserRole.student,
                icon: Icon(Icons.school_outlined),
                label: Text('Student')),
            ButtonSegment(
                value: UserRole.faculty,
                icon: Icon(Icons.co_present_outlined),
                label: Text('Faculty')),
          ],
          selected: {_role},
          onSelectionChanged: (s) => setState(() => _role = s.first),
        ),
        const SizedBox(height: 8),
        Text(
          _role == UserRole.faculty
              ? 'Faculty can still play every scenario, and also get tools to '
                  'manage courses, assignments and reviews.'
              : 'You can switch roles later in Settings.',
          style: t.textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _learning(ThemeData t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Your learning (optional)', style: t.textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text('This helps us suggest a starting point. You can skip it.'),
        const SizedBox(height: 16),
        TextField(
          controller: _institution,
          decoration:
              const InputDecoration(labelText: 'Institution (optional)'),
        ),
        const SizedBox(height: 16),
        Text('Programme stage', style: t.textTheme.titleSmall),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final s in programStages)
              ChoiceChip(
                label: Text(s),
                selected: _stage == s,
                onSelected: (v) => setState(() => _stage = v ? s : ''),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text('Subjects you are studying now', style: t.textTheme.titleSmall),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final s in subjects)
              FilterChip(
                label: Text(s.name),
                selected: _subjects.contains(s.id),
                onSelected: (v) => setState(
                    () => v ? _subjects.add(s.id) : _subjects.remove(s.id)),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text('Career interests', style: t.textTheme.titleSmall),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final c in careerInterests)
              FilterChip(
                label: Text(c),
                selected: _interests.contains(c),
                onSelected: (v) => setState(
                    () => v ? _interests.add(c) : _interests.remove(c)),
              ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _goals,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'A personal goal',
            hintText: 'e.g. Understand cash-flow decisions',
          ),
        ),
      ],
    );
  }

  Widget _access(ThemeData t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Display and accessibility', style: t.textTheme.headlineSmall),
        const SizedBox(height: 16),
        AccessibilityControls(
          prefs: _prefs,
          onChanged: (p) => setState(() => _prefs = p),
        ),
      ],
    );
  }
}

class AccessibilityControls extends StatelessWidget {
  const AccessibilityControls(
      {super.key, required this.prefs, required this.onChanged});
  final AccessibilityPrefs prefs;
  final ValueChanged<AccessibilityPrefs> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Text size: ${(prefs.textScale * 100).round()}%'),
        Slider(
          value: prefs.textScale,
          min: 0.85,
          max: 1.6,
          divisions: 15,
          label: '${(prefs.textScale * 100).round()}%',
          onChanged: (v) => onChanged(prefs.copyWith(textScale: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('High contrast'),
          value: prefs.highContrast,
          onChanged: (v) => onChanged(prefs.copyWith(highContrast: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Reduce motion'),
          value: prefs.reduceMotion,
          onChanged: (v) => onChanged(prefs.copyWith(reduceMotion: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Show data as tables instead of charts'),
          value: prefs.preferTables,
          onChanged: (v) => onChanged(prefs.copyWith(preferTables: v)),
        ),
        const SizedBox(height: 8),
        const Text('Theme'),
        const SizedBox(height: 4),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'system', label: Text('System')),
            ButtonSegment(value: 'light', label: Text('Light')),
            ButtonSegment(value: 'dark', label: Text('Dark')),
          ],
          selected: {prefs.themeMode},
          onSelectionChanged: (s) =>
              onChanged(prefs.copyWith(themeMode: s.first)),
        ),
      ],
    );
  }
}

/// Short subject diagnostic. Results describe current understanding and
/// point to a starting concept; they never label the learner.
class DiagnosticScreen extends StatefulWidget {
  const DiagnosticScreen({super.key, required this.subjectId});
  final String subjectId;

  @override
  State<DiagnosticScreen> createState() => _DiagnosticScreenState();
}

class _DiagnosticScreenState extends State<DiagnosticScreen> {
  final Map<int, int> _answers = {};
  bool _submitted = false;

  @override
  Widget build(BuildContext context) {
    final qs = diagnostics[widget.subjectId] ?? const <Mcq>[];
    final subject = subjects.firstWhere((s) => s.id == widget.subjectId);
    final t = Theme.of(context);
    final correct =
        _answers.entries.where((e) => qs[e.key].correct == e.value).length;
    return Scaffold(
      appBar: AppBar(title: Text('${subject.name} check-in')),
      body: PageBody(
        maxWidth: 720,
        children: [
          Text('Three short questions to find a useful starting point. This '
              'is not a test and is not shared with anyone.',
              style: t.textTheme.bodyMedium),
          const SizedBox(height: 12),
          for (var i = 0; i < qs.length; i++)
            McqCard(
              index: i,
              mcq: qs[i],
              selected: _answers[i],
              revealed: _submitted,
              onSelect: _submitted
                  ? null
                  : (v) => setState(() => _answers[i] = v),
            ),
          if (!_submitted)
            FilledButton(
              onPressed: _answers.length == qs.length
                  ? () async {
                      final store = context.storeRead;
                      final p = store.profile!;
                      await store.saveProfile(p.copyWith(diagnostics: {
                        ...p.diagnostics,
                        widget.subjectId: DiagnosticResult(
                            widget.subjectId, Map.of(_answers), DateTime.now()),
                      }));
                      setState(() => _submitted = true);
                    }
                  : null,
              child: const Text('See my starting point'),
            )
          else
            SectionCard(
              title: 'Your starting point',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(correct == qs.length
                      ? 'You already recognise the core ideas here. A '
                          'simulation is a good next step.'
                      : 'You answered $correct of ${qs.length} in line with '
                          'the model answers. The concepts below are worth a '
                          'quick look before or during your first simulation.'),
                  const SizedBox(height: 8),
                  for (final rec in context.store.recommendations()
                      .where((r) => scenarios.any((s) =>
                          s.subjectId == widget.subjectId &&
                          r.contains(s.title))))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.flag_outlined),
                      title: Text(rec),
                    ),
                  const SizedBox(height: 8),
                  FilledButton.tonal(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class McqCard extends StatelessWidget {
  const McqCard({
    super.key,
    required this.index,
    required this.mcq,
    required this.selected,
    required this.revealed,
    required this.onSelect,
  });
  final int index;
  final Mcq mcq;
  final int? selected;
  final bool revealed;
  final ValueChanged<int>? onSelect;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return SectionCard(
      title: 'Question ${index + 1}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(mcq.question),
          const SizedBox(height: 8),
          RadioGroup<int>(
            groupValue: selected,
            onChanged: (v) {
              if (v != null && onSelect != null) onSelect!(v);
            },
            child: Column(
              children: [
                for (var o = 0; o < mcq.options.length; o++)
                  RadioListTile<int>(
                    contentPadding: EdgeInsets.zero,
                    value: o,
                    enabled: onSelect != null,
                    title: Text(mcq.options[o]),
                    secondary: revealed && o == mcq.correct
                        ? Icon(Icons.check_circle, color: c.primary)
                        : null,
                  ),
              ],
            ),
          ),
          if (revealed)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.secondaryContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(mcq.explanation,
                  style: TextStyle(color: c.onSecondaryContainer)),
            ),
        ],
      ),
    );
  }
}
