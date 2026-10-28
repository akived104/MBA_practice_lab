import 'package:flutter/material.dart';

import '../../../content/catalog.dart';
import '../../../core/format.dart';
import '../../../data/models.dart';
import '../../../engine/registry.dart';
import '../../store_scope.dart';
import '../../widgets/common.dart';
import 'class_dashboard.dart';
import 'faculty_admin.dart';
import 'review_screen.dart';

/// Faculty and administrator tools (spec section 8).
class FacultyScreen extends StatelessWidget {
  const FacultyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 6,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Faculty'),
          bottom: const TabBar(isScrollable: true, tabs: [
            Tab(text: 'Courses'),
            Tab(text: 'Assignments'),
            Tab(text: 'Class dashboard'),
            Tab(text: 'Reviews'),
            Tab(text: 'Scenario authoring'),
            Tab(text: 'Administration'),
          ]),
        ),
        body: const TabBarView(children: [
          _CoursesTab(),
          _AssignmentsTab(),
          ClassDashboard(),
          ReviewQueue(),
          AuthoringTab(),
          AdminTab(),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ courses

class _CoursesTab extends StatelessWidget {
  const _CoursesTab();

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    return PageBody(
      children: [
        Row(children: [
          const Expanded(
              child: Text('Organise access with courses, cohorts, enrolment '
                  'and teams.')),
          FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('New course'),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const CourseEditor())),
          ),
        ]),
        const SizedBox(height: 12),
        if (store.courses.isEmpty)
          const EmptyState(
              icon: Icons.class_outlined,
              title: 'No courses yet',
              message: 'Create a course to enrol students and set '
                  'assignments.'),
        for (final c in store.courses)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              leading: const Icon(Icons.class_outlined),
              title: Text('${c.code.isNotEmpty ? '${c.code} · ' : ''}${c.name}'),
              subtitle: Text('${c.cohort.isNotEmpty ? '${c.cohort} · ' : ''}'
                  '${c.students.length} students · ${c.teams.length} teams · '
                  '${store.assignments.where((a) => a.courseId == c.id).length} assignments'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => CourseEditor(courseId: c.id))),
            ),
          ),
      ],
    );
  }
}

const teamRoles = [
  'General manager',
  'Finance lead',
  'Marketing lead',
  'Operations lead',
  'People lead',
];

class CourseEditor extends StatefulWidget {
  const CourseEditor({super.key, this.courseId});
  final String? courseId;

  @override
  State<CourseEditor> createState() => _CourseEditorState();
}

class _CourseEditorState extends State<CourseEditor> {
  Course? _c;
  final _enrol = TextEditingController();

  @override
  void dispose() {
    _enrol.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final existing = widget.courseId == null
        ? null
        : store.courses.where((c) => c.id == widget.courseId).firstOrNull;
    final c = _c ??= existing != null
        ? Course.fromJson(existing.toJson())
        : Course(
            id: newId('course'),
            name: '',
            code: '',
            cohort: '',
            createdAt: DateTime.now());
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(existing == null ? 'New course' : c.name),
        actions: [
          if (existing != null)
            IconButton(
              tooltip: 'Delete course',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await confirm(context,
                    title: 'Delete course?',
                    message: 'Its assignments are deleted too. Student '
                        'attempts are kept.',
                    destructive: true,
                    confirmLabel: 'Delete');
                if (ok && context.mounted) {
                  await store.deleteCourse(c.id);
                  if (context.mounted) Navigator.pop(context);
                }
              },
            ),
        ],
      ),
      body: PageBody(
        maxWidth: 760,
        children: [
          JournalField(
              label: 'Course name',
              initial: c.name,
              maxLines: 1,
              onChanged: (v) => setState(() => c.name = v)),
          JournalField(
              label: 'Course code',
              initial: c.code,
              maxLines: 1,
              onChanged: (v) => c.code = v),
          JournalField(
              label: 'Cohort (e.g. MBA 2026 Section B)',
              initial: c.cohort,
              maxLines: 1,
              onChanged: (v) => c.cohort = v),
          SectionCard(
            title: 'Enrolment',
            subtitle: '${c.students.length} students',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _enrol,
                      decoration: const InputDecoration(
                          labelText: 'Add students (comma-separated names or '
                              'emails)'),
                      onSubmitted: (_) => _addStudents(c),
                    ),
                  ),
                  IconButton(
                      tooltip: 'Add',
                      onPressed: () => _addStudents(c),
                      icon: const Icon(Icons.person_add_alt)),
                ]),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final s in c.students)
                      InputChip(
                        label: Text(s),
                        onDeleted: () => setState(() => c.students.remove(s)),
                      ),
                  ],
                ),
              ],
            ),
          ),
          SectionCard(
            title: 'Teams',
            subtitle: 'Structured roles for team discussion and the capstone',
            trailing: TextButton.icon(
              icon: const Icon(Icons.group_add_outlined),
              label: const Text('Add team'),
              onPressed: () => setState(() => c.teams.add(Team(
                  id: newId('team'), name: 'Team ${c.teams.length + 1}'))),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (c.teams.isNotEmpty && c.students.isNotEmpty)
                  TextButton(
                    onPressed: () => setState(() => _autoAllocate(c)),
                    child: const Text('Allocate students automatically'),
                  ),
                for (var i = 0; i < c.teams.length; i++)
                  _TeamEditor(
                    team: c.teams[i],
                    students: c.students,
                    onChanged: (tm) => setState(() => c.teams[i] = tm),
                    onDelete: () => setState(() => c.teams.removeAt(i)),
                  ),
                if (c.teams.isEmpty)
                  Text('No teams yet.', style: t.textTheme.bodySmall),
              ],
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: c.name.trim().isEmpty
                  ? null
                  : () async {
                      await store.saveCourse(c);
                      if (context.mounted) Navigator.pop(context);
                    },
              child: const Text('Save course'),
            ),
          ),
        ],
      ),
    );
  }

  void _addStudents(Course c) {
    final names = _enrol.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty && !c.students.contains(s));
    setState(() {
      c.students.addAll(names);
      _enrol.clear();
    });
  }

  void _autoAllocate(Course c) {
    final teams = [for (var i = 0; i < c.teams.length; i++) <String, String>{}];
    for (var i = 0; i < c.students.length; i++) {
      final ti = i % teams.length;
      final role = teamRoles[teams[ti].length % teamRoles.length];
      teams[ti][c.students[i]] = role;
    }
    for (var i = 0; i < c.teams.length; i++) {
      c.teams[i] = Team(id: c.teams[i].id, name: c.teams[i].name, members: teams[i]);
    }
  }
}

class _TeamEditor extends StatelessWidget {
  const _TeamEditor({
    required this.team,
    required this.students,
    required this.onChanged,
    required this.onDelete,
  });
  final Team team;
  final List<String> students;
  final ValueChanged<Team> onChanged;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final unassigned =
        students.where((s) => !team.members.containsKey(s)).toList();
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text(team.name,
                    style: Theme.of(context).textTheme.titleSmall),
              ),
              if (unassigned.isNotEmpty)
                PopupMenuButton<String>(
                  tooltip: 'Add member',
                  icon: const Icon(Icons.person_add_alt),
                  itemBuilder: (_) => [
                    for (final s in unassigned)
                      PopupMenuItem(value: s, child: Text(s)),
                  ],
                  onSelected: (s) => onChanged(Team(
                      id: team.id,
                      name: team.name,
                      members: {...team.members, s: teamRoles.first})),
                ),
              IconButton(
                  tooltip: 'Remove team',
                  onPressed: onDelete,
                  icon: const Icon(Icons.close)),
            ]),
            for (final e in team.members.entries)
              Row(
                children: [
                  Expanded(child: Text(e.key)),
                  DropdownButton<String>(
                    value: e.value,
                    items: [
                      for (final r in teamRoles)
                        DropdownMenuItem(value: r, child: Text(r)),
                    ],
                    onChanged: (r) => onChanged(Team(
                        id: team.id,
                        name: team.name,
                        members: {...team.members, e.key: r!})),
                  ),
                  IconButton(
                    tooltip: 'Remove member',
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: () => onChanged(Team(
                        id: team.id,
                        name: team.name,
                        members: {...team.members}..remove(e.key))),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- assignments

class _AssignmentsTab extends StatelessWidget {
  const _AssignmentsTab();

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    return PageBody(
      children: [
        Row(children: [
          const Expanded(
              child: Text('Assign scenarios, set deadlines and attempts, and '
                  'facilitate live sessions.')),
          FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('New assignment'),
            onPressed: store.courses.isEmpty
                ? null
                : () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const AssignmentBuilder())),
          ),
        ]),
        if (store.courses.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Create a course first.'),
          ),
        const SizedBox(height: 12),
        for (final a in store.assignments) _FacilitationCard(assignment: a),
      ],
    );
  }
}

class _FacilitationCard extends StatelessWidget {
  const _FacilitationCard({required this.assignment});
  final Assignment assignment;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final a = assignment;
    final engine = engineFor(a.scenarioId);
    final course = store.courses.where((c) => c.id == a.courseId).firstOrNull;
    final attempts =
        store.sessions.where((s) => s.assignmentId == a.id).toList();
    final completed =
        attempts.where((s) => s.status == SessionStatus.completed).length;
    final live = a.openRounds < engine.roundCount;
    return SectionCard(
      title: a.title,
      subtitle: '${scenarioById(a.scenarioId).title} · ${course?.name ?? '—'} · '
          'due ${formatDateTime(a.dueDate)}',
      trailing: IconButton(
        tooltip: 'Edit',
        icon: const Icon(Icons.edit_outlined),
        onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => AssignmentBuilder(assignmentId: a.id))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${attempts.length} attempts · $completed completed · '
              'max ${a.maxAttempts} per student · feedback '
              '${switch (a.feedbackRelease) {
                FeedbackRelease.afterSubmission => 'after each submission',
                FeedbackRelease.afterDebrief => 'after debrief',
                FeedbackRelease.manual => 'when you release it',
              }}'),
          const SizedBox(height: 12),
          Text('Facilitation', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<AssignmentStatus>(
                segments: const [
                  ButtonSegment(
                      value: AssignmentStatus.open,
                      icon: Icon(Icons.play_arrow),
                      label: Text('Open')),
                  ButtonSegment(
                      value: AssignmentStatus.paused,
                      icon: Icon(Icons.pause),
                      label: Text('Pause')),
                  ButtonSegment(
                      value: AssignmentStatus.closed,
                      icon: Icon(Icons.stop),
                      label: Text('Close')),
                ],
                selected: {a.status},
                onSelectionChanged: (s) {
                  a.status = s.first;
                  store.saveAssignment(a);
                },
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Rounds open: '),
                  IconButton(
                    tooltip: 'Close the latest round',
                    onPressed: a.openRounds <= 1
                        ? null
                        : () {
                            a.openRounds =
                                (a.openRounds > engine.roundCount
                                        ? engine.roundCount
                                        : a.openRounds) -
                                    1;
                            store.saveAssignment(a);
                          },
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text(live ? '${a.openRounds} of ${engine.roundCount}' : 'All'),
                  IconButton(
                    tooltip: 'Open the next round',
                    onPressed: !live
                        ? null
                        : () {
                            a.openRounds++;
                            if (a.openRounds >= engine.roundCount) {
                              a.openRounds = 99;
                            }
                            store.saveAssignment(a);
                          },
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class AssignmentBuilder extends StatefulWidget {
  const AssignmentBuilder({super.key, this.assignmentId});
  final String? assignmentId;

  @override
  State<AssignmentBuilder> createState() => _AssignmentBuilderState();
}

class _AssignmentBuilderState extends State<AssignmentBuilder> {
  Assignment? _a;
  bool _live = false;
  bool _initDone = false;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final existing = store.assignment(widget.assignmentId);
    final a = _a ??= existing != null
        ? Assignment.fromJson(existing.toJson())
        : Assignment(
            id: newId('asg'),
            courseId: store.courses.first.id,
            scenarioId: scenarios.first.id,
            title: scenarios.first.title,
            dueDate: DateTime.now().add(const Duration(days: 7)),
            createdAt: DateTime.now(),
          );
    if (!_initDone) {
      _initDone = true;
      _live = a.openRounds < engineFor(a.scenarioId).roundCount;
    }
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(existing == null ? 'New assignment' : 'Edit assignment'),
        actions: [
          if (existing != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await confirm(context,
                    title: 'Delete assignment?',
                    message: 'Student attempts are kept but no longer linked '
                        'to an active assignment.',
                    destructive: true,
                    confirmLabel: 'Delete');
                if (ok && context.mounted) {
                  await store.deleteAssignment(a.id);
                  if (context.mounted) Navigator.pop(context);
                }
              },
            ),
        ],
      ),
      body: PageBody(
        maxWidth: 760,
        children: [
          DropdownButtonFormField<String>(
            initialValue: a.courseId,
            decoration: const InputDecoration(labelText: 'Course'),
            items: [
              for (final c in store.courses)
                DropdownMenuItem(value: c.id, child: Text(c.name)),
            ],
            onChanged: (v) => setState(() =>
                _a = Assignment.fromJson({...a.toJson(), 'courseId': v})),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: a.scenarioId,
            decoration: const InputDecoration(labelText: 'Scenario'),
            items: [
              for (final s in scenarios)
                DropdownMenuItem(value: s.id, child: Text(s.title)),
            ],
            onChanged: existing != null
                ? null
                : (v) => setState(() {
                      final title = a.title == scenarioById(a.scenarioId).title
                          ? scenarioById(v!).title
                          : a.title;
                      _a = Assignment.fromJson(
                          {...a.toJson(), 'scenarioId': v, 'title': title});
                    }),
          ),
          const SizedBox(height: 12),
          JournalField(
            key: ValueKey('title-${a.scenarioId}'),
            label: 'Title shown to students',
            initial: a.title,
            maxLines: 1,
            onChanged: (v) => setState(() => a.title = v),
          ),
          JournalField(
            label: 'Instructions (optional)',
            initial: a.instructions,
            minLines: 2,
            maxLines: 5,
            onChanged: (v) => a.instructions = v,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: const Text('Deadline'),
            subtitle: Text(formatDateTime(a.dueDate)),
            trailing: const Icon(Icons.edit_calendar_outlined),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: a.dueDate,
                firstDate: DateTime.now().subtract(const Duration(days: 1)),
                lastDate: DateTime.now().add(const Duration(days: 365)),
              );
              if (d == null || !context.mounted) return;
              final time = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay.fromDateTime(a.dueDate));
              setState(() => a.dueDate = DateTime(d.year, d.month, d.day,
                  time?.hour ?? 23, time?.minute ?? 59));
            },
          ),
          const SizedBox(height: 8),
          Text('Conditions', style: t.textTheme.labelLarge),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'standard', label: Text('Standard')),
              ButtonSegment(value: 'alternative', label: Text('Alternative')),
            ],
            selected: {a.conditions},
            onSelectionChanged: (s) => setState(() => a.conditions = s.first),
          ),
          const SizedBox(height: 12),
          Row(children: [
            const Expanded(child: Text('Attempts allowed')),
            IconButton(
                onPressed: a.maxAttempts > 1
                    ? () => setState(() => a.maxAttempts--)
                    : null,
                icon: const Icon(Icons.remove)),
            Text('${a.maxAttempts}'),
            IconButton(
                onPressed: a.maxAttempts < 5
                    ? () => setState(() => a.maxAttempts++)
                    : null,
                icon: const Icon(Icons.add)),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Require answers to all reflection questions'),
            value: a.requireReflections,
            onChanged: (v) => setState(() => a.requireReflections = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Require a management memo'),
            value: a.requireMemo,
            onChanged: (v) => setState(() => a.requireMemo = v),
          ),
          const SizedBox(height: 8),
          Text('Round deadline', style: t.textTheme.labelLarge),
          Wrap(spacing: 8, children: [
            for (final m in [null, 5, 10, 15, 20])
              ChoiceChip(
                label: Text(m == null ? 'None' : '$m min'),
                selected: a.roundTimeLimitMinutes == m,
                onSelected: (_) => setState(() => a.roundTimeLimitMinutes = m),
              ),
          ]),
          const SizedBox(height: 12),
          Text('Release concept and reasoning explanations',
              style: t.textTheme.labelLarge),
          const SizedBox(height: 4),
          SegmentedButton<FeedbackRelease>(
            segments: const [
              ButtonSegment(
                  value: FeedbackRelease.afterSubmission,
                  label: Text('Each round')),
              ButtonSegment(
                  value: FeedbackRelease.afterDebrief,
                  label: Text('After debrief')),
              ButtonSegment(
                  value: FeedbackRelease.manual, label: Text('When I release')),
            ],
            selected: {a.feedbackRelease},
            onSelectionChanged: (s) =>
                setState(() => a.feedbackRelease = s.first),
          ),
          const SizedBox(height: 4),
          Text('Outcome results are always shown after each round.',
              style: t.textTheme.bodySmall),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Live session: open rounds one at a time'),
            subtitle: const Text('Students can only submit rounds you have '
                'opened from the Assignments tab.'),
            value: _live,
            onChanged: (v) => setState(() {
              _live = v;
              a.openRounds = v ? 1 : 99;
            }),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: a.title.trim().isEmpty
                  ? null
                  : () async {
                      await store.saveAssignment(a);
                      if (context.mounted) Navigator.pop(context);
                    },
              child: const Text('Save assignment'),
            ),
          ),
        ],
      ),
    );
  }
}
