import 'package:flutter/material.dart';

import '../../content/catalog.dart';
import '../../core/format.dart';
import '../../data/app_store.dart' show AuthException;
import '../../data/coach.dart';
import '../../data/models.dart';
import '../../engine/registry.dart';
import '../store_scope.dart';
import '../widgets/common.dart';
import 'onboarding_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final p = store.profile!;
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: PageBody(
        maxWidth: 760,
        children: [
          SectionCard(
            title: 'Profile',
            trailing: TextButton(
              child: const Text('Edit'),
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const _ProfileEditor())),
            ),
            child: Column(
              children: [
                InfoRow('Name', p.name),
                InfoRow('Role', p.role == UserRole.faculty ? 'Faculty' : 'Student'),
                InfoRow('Institution', p.institution.isEmpty ? '—' : p.institution),
                InfoRow('Programme stage',
                    p.programStage.isEmpty ? '—' : p.programStage),
                InfoRow(
                    'Subjects',
                    p.subjects.isEmpty
                        ? '—'
                        : p.subjects
                            .map((id) =>
                                subjects.firstWhere((s) => s.id == id).name)
                            .join(', ')),
                InfoRow('Goal', p.goals.isEmpty ? '—' : p.goals),
              ],
            ),
          ),
          SectionCard(
            title: 'Subject check-ins',
            child: Column(
              children: [
                for (final s in subjects.where((s) => subjectAvailable(s.id)))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.name),
                    subtitle: Text(p.diagnostics[s.id] == null
                        ? 'Not taken'
                        : 'Taken ${formatDate(p.diagnostics[s.id]!.takenAt)}'),
                    trailing: TextButton(
                      child: Text(p.diagnostics[s.id] == null ? 'Take' : 'Retake'),
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => DiagnosticScreen(subjectId: s.id))),
                    ),
                  ),
              ],
            ),
          ),
          SectionCard(
            title: 'Display and accessibility',
            child: AccessibilityControls(
              prefs: p.accessibility,
              onChanged: (a) => store.saveProfile(p.copyWith(accessibility: a)),
            ),
          ),
          const _CoachServerSettings(),
          SectionCard(
            title: 'Account',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InfoRow('Email', store.account?.email ?? '—'),
                InfoRow('Member since',
                    store.account == null ? '—' : formatDate(store.account!.createdAt)),
                const SizedBox(height: 12),
                const Text('Your account and progress are stored on this '
                    'device. Use Progress → Backup to move them to another '
                    'device.'),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.password),
                      label: const Text('Change password'),
                      onPressed: () => _changePassword(context),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.logout),
                      label: const Text('Log out'),
                      onPressed: store.logOut,
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('Export my data (JSON)'),
                      onPressed: () => showTextExport(context,
                          title: 'Your data', text: store.exportMyData()),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                          foregroundColor: t.colorScheme.error),
                      icon: const Icon(Icons.delete_forever_outlined),
                      label: const Text('Delete my account'),
                      onPressed: () async {
                        final ok = await confirm(context,
                            title: 'Delete your account?',
                            message: 'This permanently deletes your account, '
                                'profile, attempts, portfolio and their '
                                'reviews from this device. Export a backup '
                                'first if you want to keep them.',
                            confirmLabel: 'Delete',
                            destructive: true);
                        if (ok) await store.deleteMyAccount();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          SectionCard(
            title: 'About the models',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Results are calculated by rule-based engines '
                    'with stated, simplified teaching assumptions. Feedback '
                    'is automated and rule-based; it is grounded in your '
                    'session data, and you can challenge any item. No grades '
                    'are assigned automatically.'),
                const SizedBox(height: 8),
                for (final s in scenarios)
                  Text('${s.title}: model v${engineFor(s.id).version}',
                      style: t.textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _changePassword(BuildContext context) async {
  final oldC = TextEditingController();
  final newC = TextEditingController();
  String? error;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Change password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: oldC,
                obscureText: true,
                decoration:
                    const InputDecoration(labelText: 'Current password')),
            const SizedBox(height: 12),
            TextField(
                controller: newC,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'New password')),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(error!,
                    style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
              ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              try {
                await ctx.storeRead.changePassword(oldC.text, newC.text);
                if (ctx.mounted) Navigator.pop(ctx);
                if (context.mounted) showMessage(context, 'Password changed');
              } on AuthException catch (e) {
                setState(() => error = e.message);
              }
            },
            child: const Text('Change'),
          ),
        ],
      ),
    ),
  );
}

class _ProfileEditor extends StatefulWidget {
  const _ProfileEditor();

  @override
  State<_ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<_ProfileEditor> {
  UserProfile? _p;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final p = _p ??= store.profile!;
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: PageBody(
        maxWidth: 640,
        children: [
          JournalField(
              label: 'Name',
              initial: p.name,
              maxLines: 1,
              onChanged: (v) => setState(() => _p = _p!.copyWith(name: v))),
          JournalField(
              label: 'Institution',
              initial: p.institution,
              maxLines: 1,
              onChanged: (v) =>
                  setState(() => _p = _p!.copyWith(institution: v))),
          Text('Role', style: t.textTheme.titleSmall),
          const SizedBox(height: 4),
          SegmentedButton<UserRole>(
            segments: const [
              ButtonSegment(value: UserRole.student, label: Text('Student')),
              ButtonSegment(value: UserRole.faculty, label: Text('Faculty')),
            ],
            selected: {p.role},
            onSelectionChanged: (s) =>
                setState(() => _p = p.copyWith(role: s.first)),
          ),
          const SizedBox(height: 16),
          Text('Programme stage', style: t.textTheme.titleSmall),
          Wrap(spacing: 8, children: [
            for (final s in programStages)
              ChoiceChip(
                label: Text(s),
                selected: p.programStage == s,
                onSelected: (v) =>
                    setState(() => _p = p.copyWith(programStage: v ? s : '')),
              ),
          ]),
          const SizedBox(height: 16),
          Text('Subjects', style: t.textTheme.titleSmall),
          Wrap(spacing: 8, children: [
            for (final s in subjects)
              FilterChip(
                label: Text(s.name),
                selected: p.subjects.contains(s.id),
                onSelected: (v) => setState(() => _p = p.copyWith(
                    subjects: v
                        ? [...p.subjects, s.id]
                        : p.subjects.where((x) => x != s.id).toList())),
              ),
          ]),
          const SizedBox(height: 16),
          Text('Career interests', style: t.textTheme.titleSmall),
          Wrap(spacing: 8, children: [
            for (final c in careerInterests)
              FilterChip(
                label: Text(c),
                selected: p.careerInterests.contains(c),
                onSelected: (v) => setState(() => _p = p.copyWith(
                    careerInterests: v
                        ? [...p.careerInterests, c]
                        : p.careerInterests.where((x) => x != c).toList())),
              ),
          ]),
          const SizedBox(height: 16),
          JournalField(
              label: 'Personal goal',
              initial: p.goals,
              onChanged: (v) => setState(() => _p = _p!.copyWith(goals: v))),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: p.name.trim().isEmpty
                  ? null
                  : () async {
                      await store.saveProfile(_p!);
                      if (context.mounted) Navigator.pop(context);
                    },
              child: const Text('Save'),
            ),
          ),
        ],
      ),
    );
  }
}

class _CoachServerSettings extends StatefulWidget {
  const _CoachServerSettings();

  @override
  State<_CoachServerSettings> createState() => _CoachServerSettingsState();
}

class _CoachServerSettingsState extends State<_CoachServerSettings> {
  late final TextEditingController _url;
  late final TextEditingController _code;
  String? _status;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    final c = context.storeRead.coachServer;
    _url = TextEditingController(text: c.url);
    _code = TextEditingController(text: c.accessCode);
  }

  @override
  void dispose() {
    _url.dispose();
    _code.dispose();
    super.dispose();
  }

  CoachServerConfig get _config =>
      CoachServerConfig(url: _url.text.trim(), accessCode: _code.text.trim());

  Future<void> _test() async {
    if (!_config.isSet) {
      setState(() => _status = 'Enter the coach server address first.');
      return;
    }
    setState(() {
      _checking = true;
      _status = null;
    });
    try {
      final model = await context.storeRead.remoteCoach(_config).check();
      if (mounted) setState(() => _status = 'Connected. The coach uses $model.');
    } on CoachException catch (e) {
      if (mounted) setState(() => _status = e.message);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final active = store.coachServer;
    return SectionCard(
      title: 'AI case coach',
      subtitle: active.isSet
          ? 'Connected to ${active.url}'
          : 'Not connected: the offline coach is used',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('The AI coach runs on a coach server set up by your '
              'school or programme (see coach_server/README.md). Enter its '
              'address and, if your class has one, the access code. Your '
              'case record and coach messages are sent to that server.'),
          const SizedBox(height: 12),
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Coach server address',
              hintText: 'https://coach.example.org',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _code,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Access code (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          if (_status != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_status!),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: () async {
                  await store.saveCoachServer(_config);
                  if (context.mounted) showMessage(context, 'Coach settings saved.');
                },
                child: const Text('Save'),
              ),
              OutlinedButton(
                onPressed: _checking ? null : _test,
                child: Text(_checking ? 'Checking…' : 'Test connection'),
              ),
              if (store.coachServerCustom)
                TextButton(
                  onPressed: () async {
                    await store.saveCoachServer(const CoachServerConfig());
                    final c = store.coachServer;
                    setState(() {
                      _url.text = c.url;
                      _code.text = c.accessCode;
                      _status = null;
                    });
                  },
                  child: const Text('Use the default'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
