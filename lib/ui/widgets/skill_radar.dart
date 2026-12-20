import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/progress.dart';

/// A 0–100 practice score per subject: half from simulations completed,
/// half from how the subject's concepts stand.
List<(String, double)> subjectSkillScores(ProgressReport r) {
  double conceptScore(MasteryStatus s) => switch (s) {
        MasteryStatus.secure => 1,
        MasteryStatus.practised => 0.6,
        MasteryStatus.needsWork => 0.3,
        MasteryStatus.notStarted => 0,
      };
  return [
    for (final s in r.subjects)
      () {
        final done = s.available == 0 ? 0.0 : s.completed / s.available;
        final cs = r.concepts
            .where((c) => c.concept.subjectId == s.subject.id)
            .map((c) => conceptScore(c.status))
            .toList();
        final mastery =
            cs.isEmpty ? done : cs.reduce((a, b) => a + b) / cs.length;
        return (s.subject.name, (100 * (0.5 * done + 0.5 * mastery)).clamp(0, 100).toDouble());
      }(),
  ];
}

/// A radar (spider) chart of subject scores, with a text summary beside it.
class SkillRadar extends StatelessWidget {
  const SkillRadar({super.key, required this.scores});
  final List<(String, double)> scores;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    if (scores.length < 3) return const SizedBox.shrink();
    final sorted = [...scores]..sort((a, b) => b.$2.compareTo(a.$2));
    final strongest = sorted.first;
    final weakest = sorted.last;
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(strongest.$2 == 0 ? 'No scores yet' : 'Strongest: ${strongest.$1}',
            style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(
            strongest.$2 == 0
                ? 'Finish a simulation and the chart starts to grow.'
                : 'Practice score ${strongest.$2.round()} of 100',
            style: t.textTheme.bodyMedium
                ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 16),
        Text('Next focus: ${weakest.$1}',
            style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text('Practice score ${weakest.$2.round()} of 100',
            style: t.textTheme.bodyMedium
                ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 12),
        Text('Scores measure practice (simulations finished and concepts '
            'worked on), not ability.',
            style: t.textTheme.bodySmall),
      ],
    );
    final chart = Semantics(
      label: 'Skill radar. ${scores.map((s) => '${s.$1} ${s.$2.round()}').join(', ')}',
      excludeSemantics: true,
      child: SizedBox(
        width: 340,
        height: 300,
        child: CustomPaint(
          painter: _RadarPainter(
            scores: scores,
            grid: t.colorScheme.outlineVariant,
            fill: const Color(0xFF1C8C84),
            label: t.textTheme.labelSmall!
                .copyWith(color: t.colorScheme.onSurfaceVariant),
          ),
        ),
      ),
    );
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth < 620) {
        return Column(children: [Center(child: chart), const SizedBox(height: 12), summary]);
      }
      return Row(children: [chart, const SizedBox(width: 24), Expanded(child: summary)]);
    });
  }
}

class _RadarPainter extends CustomPainter {
  _RadarPainter(
      {required this.scores,
      required this.grid,
      required this.fill,
      required this.label});
  final List<(String, double)> scores;
  final Color grid;
  final Color fill;
  final TextStyle label;

  @override
  void paint(Canvas canvas, Size size) {
    final n = scores.length;
    final c = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 34;
    Offset at(int i, double k) {
      final a = -math.pi / 2 + i * 2 * math.pi / n;
      return c + Offset(math.cos(a), math.sin(a)) * radius * k;
    }

    final gridPaint = Paint()
      ..color = grid
      ..style = PaintingStyle.stroke;
    for (final k in [0.25, 0.5, 0.75, 1.0]) {
      canvas.drawPath(
          Path()..addPolygon([for (var i = 0; i < n; i++) at(i, k)], true),
          gridPaint);
    }
    for (var i = 0; i < n; i++) {
      canvas.drawLine(c, at(i, 1), gridPaint);
    }
    final shape = Path()
      ..addPolygon([
        for (var i = 0; i < n; i++) at(i, math.max(0.03, scores[i].$2 / 100))
      ], true);
    canvas.drawPath(shape, Paint()..color = fill.withValues(alpha: 0.28));
    canvas.drawPath(
        shape,
        Paint()
          ..color = fill
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5);
    for (var i = 0; i < n; i++) {
      canvas.drawCircle(at(i, math.max(0.03, scores[i].$2 / 100)), 3.5,
          Paint()..color = fill);
      final name = scores[i].$1.split(' & ').first.split(' ').first;
      final tp = TextPainter(
          text: TextSpan(text: name, style: label),
          textDirection: TextDirection.ltr)
        ..layout(maxWidth: 120);
      final p = at(i, 1.16);
      tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_RadarPainter old) => old.scores != scores;
}
