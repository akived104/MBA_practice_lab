import 'package:flutter/material.dart';

import '../../content/catalog.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../session_router.dart';
import '../store_scope.dart';
import '../widgets/common.dart';
import '../widgets/brand.dart';
import 'concept_screen.dart';
import 'onboarding_screen.dart';
import 'scenario_detail_screen.dart';

/// Student dashboard: resume, assignments, suggested next steps and
/// evidence-based practice suggestions (Discover → Improve).
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onNavigate});
  final ValueChanged<int> onNavigate;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final p = store.profile!;
    final t = Theme.of(context);
    final active = store.mySessions
        .where((s) => s.status != SessionStatus.completed)
        .toList();
    final completed = store.mySessions
        .where((s) => s.status == SessionStatus.completed)
        .toList();
    final openAssignments = store.assignments
        .where((a) => a.status != AssignmentStatus.closed)
        .toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final weak = store.weakConcepts().take(3).toList();
    final recs = store.recommendations();
    final untested = subjects
        .where((s) => subjectAvailable(s.id) && !p.diagnostics.containsKey(s.id))
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('MBA Practice Lab')),
      body: PageBody(
        children: [
          _WelcomeBanner(
            name: p.name,
            goal: p.goals,
            completed: completed.length,
            onNavigate: onNavigate,
          ),
          const SizedBox(height: 16),
          if (active.isNotEmpty)
            SectionCard(
              title: 'Continue where you left off',
              subtitle: 'Your progress is saved after every step.',
              child: Column(
                children: [
                  for (final s in active.take(4))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.play_circle_outline),
                      title: Text(scenarioById(s.scenarioId).title),
                      subtitle: Text('${statusLabel(s)} · '
                          '${conditionLabel(s.conditions)} · '
                          'updated ${formatDateTime(s.updatedAt)}'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openSession(context, s),
                    ),
                ],
              ),
            ),
          if (openAssignments.isNotEmpty)
            SectionCard(
              title: 'Assignments',
              child: Column(
                children: [
                  for (final a in openAssignments)
                    _AssignmentTile(assignment: a),
                ],
              ),
            ),
          SectionCard(
            title: 'Suggested next',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (recs.isEmpty)
                  const Text('You have completed every available scenario. '
                      'Try a replay under new conditions to test whether '
                      'your strategy transfers.'),
                for (final r in recs)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.flag_outlined),
                    title: Text(r),
                    onTap: () {
                      final match = scenarios
                          .where((s) => r.contains(s.title))
                          .toList();
                      if (match.isNotEmpty) {
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => ScenarioDetailScreen(
                                    scenarioId: match.first.id)));
                      }
                    },
                  ),
                if (untested.isNotEmpty) ...[
                  const Divider(),
                  Text('Find your starting point with a 3-question check-in:',
                      style: t.textTheme.bodySmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in untested)
                        ActionChip(
                          avatar: const Icon(Icons.quiz_outlined, size: 18),
                          label: Text(s.name),
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) =>
                                      DiagnosticScreen(subjectId: s.id))),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (weak.isNotEmpty)
            SectionCard(
              title: 'Practise next',
              subtitle: 'Based on your own answers and feedback — not a '
                  'judgement of ability.',
              child: Column(
                children: [
                  for (final w in weak)
                    if (conceptById(w.conceptId) case final c?)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.lightbulb_outline),
                        title: Text(c.name),
                        subtitle: Text('Evidence: ${w.evidence.take(2).join('; ')}'
                            '${w.evidence.length > 2 ? ' and ${w.evidence.length - 2} more' : ''}'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                    ConceptScreen(conceptId: c.id))),
                      ),
                ],
              ),
            ),
          if (completed.isNotEmpty)
            SectionCard(
              title: 'Completed',
              trailing: TextButton(
                  onPressed: () => onNavigate(3),
                  child: const Text('Progress')),
              child: Column(
                children: [
                  for (final s in completed.take(5))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.task_alt),
                      title: Text(scenarioById(s.scenarioId).title),
                      subtitle: Text('${conditionLabel(s.conditions)}'
                          '${s.replayKind != null ? ' · replay' : ''} · '
                          '${formatDate(s.completedAt ?? s.updatedAt)}'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openSession(context, s),
                    ),
                ],
              ),
            ),
          SectionCard(
            child: Row(
              children: [
                const Icon(Icons.auto_awesome_outlined),
                const SizedBox(width: 12),
                const Expanded(
                    child: Text('Not sure what to practise next? Your practice '
                        'coach reads your results, plans your week and drills '
                        'you on weak concepts.')),
                TextButton(
                    onPressed: () => onNavigate(4),
                    child: const Text('Coach')),
              ],
            ),
          ),
          SectionCard(
            child: Row(
              children: [
                const Icon(Icons.newspaper_outlined),
                const SizedBox(width: 12),
                const Expanded(
                    child: Text('Interviewing soon? Catch up on the tools and '
                        'current themes in your field in Insights.')),
                TextButton(
                    onPressed: () => onNavigate(2),
                    child: const Text('Insights')),
              ],
            ),
          ),
          if (active.isEmpty && completed.isEmpty)
            SectionCard(
              child: Row(
                children: [
                  const Icon(Icons.explore_outlined),
                  const SizedBox(width: 12),
                  const Expanded(
                      child: Text('Browse the scenario library to start '
                          'your first simulation.')),
                  FilledButton(
                      onPressed: () => onNavigate(1),
                      child: const Text('Discover')),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

String conditionLabel(String c) =>
    c == 'alternative' ? 'Alternative conditions' : 'Standard conditions';

class _AssignmentTile extends StatelessWidget {
  const _AssignmentTile({required this.assignment});
  final Assignment assignment;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final a = assignment;
    final info = scenarioById(a.scenarioId);
    final used = store.attemptsFor(a.id);
    final overdue = DateTime.now().isAfter(a.dueDate);
    final inProgress = store.mySessions.where((s) =>
        s.assignmentId == a.id && s.status != SessionStatus.completed);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(a.status == AssignmentStatus.paused
          ? Icons.pause_circle_outline
          : Icons.assignment_outlined),
      title: Text(a.title),
      subtitle: Text('${info.title} · due ${formatDateTime(a.dueDate)}'
          '${overdue ? ' (past due)' : ''} · attempts $used/${a.maxAttempts}'
          '${a.status == AssignmentStatus.paused ? ' · paused by instructor' : ''}'),
      trailing: inProgress.isNotEmpty
          ? FilledButton.tonal(
              onPressed: () => openSession(context, inProgress.first),
              child: const Text('Resume'))
          : FilledButton.tonal(
              onPressed: used >= a.maxAttempts
                  ? null
                  : () async {
                      final s = await guarded(
                          context,
                          () => store.startSession(
                              scenarioId: a.scenarioId, assignmentId: a.id));
                      if (s != null && context.mounted) {
                        openSession(context, s);
                      }
                    },
              child: const Text('Start')),
    );
  }
}

/// The banner at the top of Home: greeting, tagline and the two main ways in.
class _WelcomeBanner extends StatelessWidget {
  const _WelcomeBanner({
    required this.name,
    required this.goal,
    required this.completed,
    required this.onNavigate,
  });
  final String name;
  final String goal;
  final int completed;
  final ValueChanged<int> onNavigate;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    const on = Colors.white;
    return Container(
      decoration: brandDecoration(context, radius: 16),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Welcome back, $name',
            style: t.textTheme.headlineSmall?.copyWith(
              color: on,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            completed == 0
                ? 'Your first decision is waiting. Pick a simulation and '
                      'see what your choices do to the business.'
                : '$completed simulation${completed == 1 ? '' : 's'} '
                      'completed. What will you decide next?',
            style: t.textTheme.bodyLarge?.copyWith(
              color: on.withValues(alpha: 0.9),
            ),
          ),
          if (goal.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Your goal: $goal',
              style: t.textTheme.bodyMedium?.copyWith(
                color: on.withValues(alpha: 0.8),
              ),
            ),
          ],
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: on,
                  foregroundColor: const Color(0xFF0E2A47),
                ),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Explore simulations'),
                onPressed: () => onNavigate(1),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: on,
                  side: BorderSide(color: on.withValues(alpha: 0.6)),
                ),
                icon: const Icon(Icons.psychology_alt_outlined),
                label: const Text('Ask your coach'),
                onPressed: () => onNavigate(4),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
