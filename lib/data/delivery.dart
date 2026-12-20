import 'coach.dart';

/// Filler words and phrases counted in spoken answers.
const fillerWords = [
  'um', 'umm', 'uh', 'uhh', 'er', 'erm', 'hmm', 'like', 'basically',
  'actually', 'literally', 'you know', 'i mean', 'sort of', 'kind of',
  'so yeah',
];

int countFillers(String text) {
  final t = ' ${text.toLowerCase().replaceAll(RegExp(r"[^a-z' ]"), ' ')} '
      .replaceAll(RegExp(r'\s+'), ' ');
  var n = 0;
  for (final f in fillerWords) {
    n += RegExp(' ${RegExp.escape(f)} ').allMatches(t).length;
  }
  return n;
}

int wordCount(String text) =>
    RegExp(r"[A-Za-z0-9₹%.']+").allMatches(text).length;

/// Whether the first sentence gives a position (a recommendation, a
/// number, or a clear verdict) rather than background.
bool answersFirst(String text) {
  final first = text.trim().split(RegExp(r'(?<=[.!?])\s')).first.toLowerCase();
  if (RegExp(r'\d').hasMatch(first)) return true;
  const cues = [
    'i would', "i'd", 'i recommend', 'my recommendation', 'my answer',
    'i chose', 'i decided', 'we should', 'the answer', 'yes', 'no',
    'because', 'the main reason', 'in short', 'my view',
  ];
  return cues.any((c) => RegExp('\\b${RegExp.escape(c)}\\b').hasMatch(first));
}

/// Delivery feedback across the spoken answers of one conversation.
class DeliveryReport {
  const DeliveryReport({
    required this.answers,
    required this.wordsPerMinute,
    required this.fillers,
    required this.fillersPerHundred,
    required this.longPauses,
    required this.answerFirstShare,
    required this.tips,
  });

  final int answers;
  final int wordsPerMinute;
  final int fillers;
  final double fillersPerHundred;
  final int longPauses;

  /// Share of answers (0–1) that opened with a position.
  final double answerFirstShare;
  final List<String> tips;
}

/// Null when no answer in [turns] was spoken.
DeliveryReport? deliveryReport(List<CoachTurn> turns) {
  final spoken = [
    for (final t in turns)
      if (!t.fromCoach && t.voice != null) t
  ];
  if (spoken.isEmpty) return null;
  var words = 0, fillers = 0, pauses = 0, first = 0;
  var seconds = 0.0;
  for (final t in spoken) {
    final v = t.voice!;
    words += wordCount(v.transcript);
    fillers += countFillers(v.transcript);
    pauses += v.longPauses;
    seconds += v.seconds;
    if (answersFirst(t.text)) first++;
  }
  final wpm = seconds < 1 ? 0 : (words / seconds * 60).round();
  final per100 = words == 0 ? 0.0 : fillers / words * 100;
  final share = first / spoken.length;
  final tips = <String>[
    if (wpm > 170)
      'You spoke at about $wpm words a minute. Slow down to 130–160 so '
          'the interviewer can follow your numbers.',
    if (wpm > 0 && wpm < 110)
      'You spoke at about $wpm words a minute. Aim for 130–160: decide '
          'your point before you start speaking.',
    if (per100 >= 3)
      'About ${per100.toStringAsFixed(1)} filler words per 100. Replace '
          '"um" and "like" with a short silent pause.',
    if (pauses > spoken.length)
      '$pauses long pauses. Structure first ("three points: …") so you '
          'are not searching mid-sentence.',
    if (share < 0.5)
      'Most answers opened with background. Lead with your answer or '
          'recommendation, then give the reasons.',
  ];
  if (tips.isEmpty) {
    tips.add('Clear delivery: steady pace, few fillers and answer-first.');
  }
  return DeliveryReport(
    answers: spoken.length,
    wordsPerMinute: wpm,
    fillers: fillers,
    fillersPerHundred: per100,
    longPauses: pauses,
    answerFirstShare: share,
    tips: tips,
  );
}
