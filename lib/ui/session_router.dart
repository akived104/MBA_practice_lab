import 'package:flutter/material.dart';

import '../data/models.dart';
import 'screens/debrief_screen.dart';
import 'screens/prepare_screen.dart';
import 'screens/round_result_screen.dart';
import 'screens/session_summary_screen.dart';
import 'screens/workspace_screen.dart';

/// Opens the right screen for a session's current state. This is how
/// interrupted sessions are recovered: the session itself records where the
/// student was, so reopening it resumes at the same step.
Future<void> openSession(BuildContext context, SimSession s,
    {bool replace = false}) {
  final Widget page;
  switch (s.status) {
    case SessionStatus.preparing:
      page = PrepareScreen(sessionId: s.id);
    case SessionStatus.inProgress:
      page = s.awaitingReflection
          ? RoundResultScreen(sessionId: s.id, round: s.rounds.last.round)
          : WorkspaceScreen(sessionId: s.id);
    case SessionStatus.debrief:
      page = s.awaitingReflection
          ? RoundResultScreen(sessionId: s.id, round: s.rounds.last.round)
          : DebriefScreen(sessionId: s.id);
    case SessionStatus.completed:
      page = SessionSummaryScreen(sessionId: s.id);
  }
  final route = MaterialPageRoute<void>(builder: (_) => page);
  return replace
      ? Navigator.of(context).pushReplacement(route)
      : Navigator.of(context).push(route);
}

String statusLabel(SimSession s) => switch (s.status) {
      SessionStatus.preparing => 'Preparing',
      SessionStatus.inProgress => s.awaitingReflection
          ? 'Reflect on round ${s.rounds.last.round}'
          : 'Round ${s.nextRound}',
      SessionStatus.debrief => 'Debrief',
      SessionStatus.completed => 'Completed',
    };
