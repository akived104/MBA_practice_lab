import 'package:flutter/material.dart';

import '../../content/catalog.dart';
import '../../core/format.dart';
import '../../data/coach.dart';
import '../coach_case.dart';
import '../store_scope.dart';
import '../widgets/common.dart';

const coachModeLabels = {
  CoachMode.debrief: 'Debrief',
  CoachMode.interview: 'Mock interview',
};

/// Entry point to the case coach for one attempt: start a debrief or a
/// mock interview, or reopen an earlier conversation.
class CoachLauncherCard extends StatelessWidget {
  const CoachLauncherCard(
      {super.key, required this.sessionId, this.interview = true});
  final String sessionId;

  /// Whether to offer the mock interview (it needs a finished attempt).
  final bool interview;

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final threads = store.coachThreadsFor(sessionId);
    final ai = store.coachServer.isSet;
    void open(CoachMode mode, {String? threadId}) => Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => CoachScreen(
                sessionId: sessionId, mode: mode, threadId: threadId)));
    return SectionCard(
      title: 'AI case coach',
      subtitle: ai
          ? 'Talk through your decisions, then practise the case as an '
              'interview'
          : 'Offline coach: scripted questions and automated feedback. '
              'Your school can connect the AI coach.',
      trailing: Pill(ai ? 'AI' : 'Offline',
          icon: ai ? Icons.auto_awesome : Icons.cloud_off),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                icon: const Icon(Icons.forum_outlined),
                label: const Text('Debrief my decisions'),
                onPressed: () => open(CoachMode.debrief),
              ),
              if (interview)
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.record_voice_over_outlined),
                  label: const Text('Mock interview on this case'),
                  onPressed: () => open(CoachMode.interview),
                ),
            ],
          ),
          if (threads.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final th in threads.take(5))
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(th.mode == CoachMode.debrief
                    ? Icons.forum_outlined
                    : Icons.record_voice_over_outlined),
                title: Text(coachModeLabels[th.mode]!),
                subtitle: Text('${formatDateTime(th.updatedAt)} · '
                    '${th.studentTurns} answers'
                    '${th.feedback == null ? '' : ' · scored ${th.feedback!.overall}/5'}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open(th.mode, threadId: th.id),
              ),
          ],
        ],
      ),
    );
  }
}

class CoachScreen extends StatefulWidget {
  const CoachScreen(
      {super.key, required this.sessionId, required this.mode, this.threadId});
  final String sessionId;
  final CoachMode mode;

  /// An earlier conversation to continue; a new one starts when null.
  final String? threadId;

  @override
  State<CoachScreen> createState() => _CoachScreenState();
}

class _CoachScreenState extends State<CoachScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  CoachThread? _thread;
  CoachCase? _case;
  bool _offline = false;
  bool _busy = false;
  bool _scoring = false;
  CoachException? _error;

  /// What to retry after an error: a reply or the feedback.
  Future<void> Function()? _retry;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_thread != null) return;
    final store = context.storeRead;
    final s = store.session(widget.sessionId)!;
    _case = coachCaseFor(s);
    _offline = !store.coachServer.isSet;
    final existing =
        widget.threadId == null ? null : store.coachThread(widget.threadId!);
    _thread = existing ??
        CoachThread.start(s.id, store.account?.id ?? '', widget.mode);
    if (_thread!.turns.isEmpty) {
      Future.microtask(_askCoach);
    } else {
      _scrollToEnd();
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  CoachBackend get _backend =>
      context.storeRead.coachBackend(offline: _offline);

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut);
      }
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
      _retry = null;
    });
    _scrollToEnd();
    try {
      await action();
    } on CoachException catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _retry = action;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
      _scrollToEnd();
    }
  }

  Future<void> _askCoach() => _run(() async {
        final th = _thread!;
        final backend = _backend;
        final text = await backend.reply(widget.mode, _case!, th.turns);
        th.turns.add(CoachTurn('coach', text, DateTime.now()));
        if (backend.isAi) th.usedAi = true;
        if (mounted) await context.storeRead.saveCoachThread(th);
      });

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty || _busy) return;
    _input.clear();
    final th = _thread!;
    setState(() => th.turns.add(CoachTurn('student', text, DateTime.now())));
    await context.storeRead.saveCoachThread(th);
    await _askCoach();
  }

  Future<void> _finishInterview() => _run(() async {
        final th = _thread!;
        setState(() => _scoring = true);
        try {
          final fb = await _backend.feedback(_case!, th.turns);
          if (mounted) await context.storeRead.recordInterviewFeedback(th, fb);
        } finally {
          if (mounted) setState(() => _scoring = false);
        }
      });

  void _useOffline() {
    final retry = _retry;
    setState(() {
      _offline = true;
      _error = null;
    });
    if (retry != null) retry();
  }

  @override
  Widget build(BuildContext context) {
    context.store; // rebuild on store changes
    final th = _thread!;
    final t = Theme.of(context);
    final interview = widget.mode == CoachMode.interview;
    final finished = th.feedback != null;
    final info = scenarioById(context.storeRead
        .session(widget.sessionId)!
        .scenarioId);
    return Scaffold(
      appBar: AppBar(
        title: Text('${coachModeLabels[widget.mode]} · ${info.title}',
            overflow: TextOverflow.ellipsis),
        actions: [
          if (interview && !finished)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                icon: const Icon(Icons.flag_outlined),
                label: const Text('End and get feedback'),
                onPressed: _busy || th.studentTurns == 0
                    ? null
                    : _finishInterview,
              ),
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
                    _Intro(
                        mode: widget.mode, offline: _offline, usedAi: th.usedAi),
                    for (final turn in th.turns) _Bubble(turn: turn),
                    if (_busy)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(children: [
                          const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2)),
                          const SizedBox(width: 12),
                          Text(_scoring
                              ? 'Scoring your interview…'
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
                                    onPressed: _retry == null
                                        ? null
                                        : () => _retry!(),
                                    child: const Text('Try again')),
                                if (!_offline && _error!.offlineHelps)
                                  TextButton(
                                      onPressed: _useOffline,
                                      child: const Text(
                                          'Continue with the offline coach')),
                              ]),
                            ],
                          ),
                        ),
                      ),
                    if (th.feedback != null)
                      InterviewFeedbackCard(feedback: th.feedback!),
                  ],
                ),
              ),
              if (!finished) _composer(t, interview),
              if (finished)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Text(
                      'This interview is finished. Start another from the '
                      'simulation summary to try again.',
                      style: t.textTheme.bodySmall),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _composer(ThemeData t, bool interview) {
    final quick = interview
        ? const ['Can I take a moment to structure my thoughts?',
            'Could you repeat the key numbers?']
        : const ["I'm not sure. Can you give me a hint?",
            "Let's wrap up with the key takeaways."];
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
                for (final q in quick)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      label: Text(q),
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
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(
                      hintText:
                          interview ? 'Your answer…' : 'Reply to the coach…',
                      border: const OutlineInputBorder(),
                      counterText: '',
                      isDense: true,
                    ),
                  ),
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
  const _Intro(
      {required this.mode, required this.offline, required this.usedAi});
  final CoachMode mode;
  final bool offline;
  final bool usedAi;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final text = mode == CoachMode.debrief
        ? 'The coach asks about the decisions you made, one question at a '
            'time. Answer in your own words, and use numbers from your '
            'results where you can.'
        : 'This is a practice case interview based on the simulation. Answer '
            'as you would in a real interview. When you have given your '
            'recommendation, choose "End and get feedback".';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(spacing: 6, runSpacing: 4, children: [
            Pill(offline ? 'Offline coach' : 'AI coach (Claude)',
                icon: offline ? Icons.cloud_off : Icons.auto_awesome),
            if (offline && usedAi) const Pill('Earlier replies from the AI coach'),
            const SimulatedBadge(),
          ]),
          const SizedBox(height: 8),
          Text(text),
          const SizedBox(height: 4),
          Text(
              offline
                  ? 'The offline coach uses scripted, case-specific questions '
                      'and simple automated checks.'
                  : 'The AI coach can make mistakes. Your case record and '
                      'messages are sent to the coach server to generate '
                      'replies.',
              style: t.textTheme.bodySmall
                  ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.turn});
  final CoachTurn turn;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final coach = turn.fromCoach;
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
            child: SelectableText(turn.text,
                style: TextStyle(
                    color: coach ? c.onSurface : c.onPrimaryContainer)),
          ),
        ),
      ),
    );
  }
}

class InterviewFeedbackCard extends StatelessWidget {
  const InterviewFeedbackCard({super.key, required this.feedback});
  final InterviewFeedback feedback;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final f = feedback;
    return SectionCard(
      title: 'Interview feedback · ${f.overall}/5',
      subtitle: f.automated
          ? 'Automated estimate from the offline coach'
          : 'From the AI coach. Practice feedback, not a grade.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (f.summary.isNotEmpty) Text(f.summary),
          const SizedBox(height: 12),
          for (final s in f.scores)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(
                        child: Text(s.dimension,
                            style: t.textTheme.titleSmall)),
                    Text('${s.score}/5'),
                  ]),
                  const SizedBox(height: 4),
                  LinearProgressIndicator(
                    value: s.score / 5,
                    semanticsLabel: '${s.dimension} ${s.score} out of 5',
                  ),
                  if (s.comment.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(s.comment, style: t.textTheme.bodySmall),
                    ),
                ],
              ),
            ),
          if (f.strengths.isNotEmpty) ...[
            Text('What went well', style: t.textTheme.titleSmall),
            BulletList(f.strengths, icon: Icons.check_circle_outline),
            const SizedBox(height: 8),
          ],
          if (f.improvements.isNotEmpty) ...[
            Text('To work on', style: t.textTheme.titleSmall),
            BulletList(f.improvements, icon: Icons.trending_up),
            const SizedBox(height: 8),
          ],
          if (f.strongerAnswer.isNotEmpty) ...[
            Text(f.automated ? 'Ideas to include' : 'A stronger closing answer',
                style: t.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(f.strongerAnswer),
          ],
        ],
      ),
    );
  }
}
