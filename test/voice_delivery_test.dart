import 'package:flutter_test/flutter_test.dart';
import 'package:mba_practice_lab/data/coach.dart';
import 'package:mba_practice_lab/data/delivery.dart';
import 'package:mba_practice_lab/ui/voice.dart';

void main() {
  test('counts filler words and spots answer-first openings', () {
    expect(countFillers('Um so like I basically think, you know, yes'), 4);
    expect(answersFirst('I would hold the price at 95,000. Because…'), isTrue);
    expect(answersFirst('Well, there were many things going on.'), isFalse);
  });

  test('delivery report uses only spoken answers', () {
    final now = DateTime(2026);
    final turns = [
      CoachTurn('coach', 'Why did you cut price?', now),
      CoachTurn('student', 'Typed answer', now),
      CoachTurn('student', 'Um well like there was a lot going on in the '
          'market um and so we basically cut the price', now,
          voice: const SpokenAnswer(
              transcript: 'um well like there was a lot going on in the '
                  'market um and so we basically cut the price',
              seconds: 4,
              longPauses: 3)),
    ];
    final r = deliveryReport(turns)!;
    expect(r.answers, 1);
    expect(r.fillers, 4);
    expect(r.wordsPerMinute, greaterThan(170));
    expect(r.tips.length, greaterThanOrEqualTo(3));
    expect(deliveryReport(turns.take(2).toList()), isNull);
  });

  test('spoken answers survive a save and reload', () {
    final t = CoachTurn('student', 'x', DateTime(2026),
        voice: const SpokenAnswer(transcript: 'x', seconds: 2, longPauses: 1));
    final back = CoachTurn.fromJson(t.toJson());
    expect(back.voice!.seconds, 2);
    expect(back.voice!.longPauses, 1);
  });

  test('speakable strips markdown and finds the board member', () {
    final s = speakable('**CFO:** Profit fell to ₹1.2 Cr. Why?');
    expect(s.speaker, 'CFO');
    expect(s.text, 'CFO: Profit fell to rupees 1.2 crore. Why?');
  });
}
