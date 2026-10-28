import 'package:flutter/material.dart';

import '../../engine/engine.dart';
import 'common.dart';

/// A small line chart with an accessible table alternative.
///
/// [points] are (label, value) pairs in order. Screen readers receive a
/// summary of every point; a toggle shows the same data as a table.
class TrendChart extends StatefulWidget {
  const TrendChart({
    super.key,
    required this.title,
    required this.points,
    required this.format,
    this.comparison,
    this.comparisonLabel,
    this.preferTable = false,
  });

  final String title;
  final List<(String, double)> points;
  final MetricFormat format;

  /// Optional second series (e.g. a replay) with the same labels.
  final List<(String, double)>? comparison;
  final String? comparisonLabel;
  final bool preferTable;

  @override
  State<TrendChart> createState() => _TrendChartState();
}

class _TrendChartState extends State<TrendChart> {
  late bool _table = widget.preferTable;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final summary = widget.points
        .map((p) => '${p.$1}: ${formatMetric(widget.format, p.$2)}')
        .join('; ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
                child: Text(widget.title, style: t.textTheme.titleSmall)),
            TextButton.icon(
              onPressed: () => setState(() => _table = !_table),
              icon: Icon(_table ? Icons.show_chart : Icons.table_rows_outlined,
                  size: 18),
              label: Text(_table ? 'Chart' : 'Table'),
            ),
          ],
        ),
        if (_table)
          DataTableView([
            [
              'Period',
              widget.comparison == null ? 'Value' : 'This attempt',
              if (widget.comparison != null)
                widget.comparisonLabel ?? 'Comparison',
            ],
            for (var i = 0; i < widget.points.length; i++)
              [
                widget.points[i].$1,
                formatMetric(widget.format, widget.points[i].$2),
                if (widget.comparison != null)
                  i < widget.comparison!.length
                      ? formatMetric(widget.format, widget.comparison![i].$2)
                      : '—',
              ],
          ])
        else
          Semantics(
            label: '${widget.title} chart. $summary',
            excludeSemantics: true,
            child: SizedBox(
              height: 160,
              child: CustomPaint(
                size: Size.infinite,
                painter: _LinePainter(
                  points: widget.points,
                  comparison: widget.comparison,
                  format: widget.format,
                  line: t.colorScheme.primary,
                  line2: t.colorScheme.tertiary,
                  grid: t.colorScheme.outlineVariant,
                  text: t.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        if (!_table && widget.comparison != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(spacing: 16, children: [
              _legend(t.colorScheme.primary, 'This attempt'),
              _legend(t.colorScheme.tertiary,
                  widget.comparisonLabel ?? 'Comparison'),
            ]),
          ),
      ],
    );
  }

  Widget _legend(Color c, String label) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 14, height: 3, color: c),
          const SizedBox(width: 6),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      );
}

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.points,
    required this.comparison,
    required this.format,
    required this.line,
    required this.line2,
    required this.grid,
    required this.text,
  });

  final List<(String, double)> points;
  final List<(String, double)>? comparison;
  final MetricFormat format;
  final Color line, line2, grid, text;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    const left = 64.0, bottom = 22.0, top = 8.0, right = 12.0;
    final w = size.width - left - right;
    final h = size.height - top - bottom;
    final all = [
      ...points.map((p) => p.$2),
      ...?comparison?.map((p) => p.$2),
    ];
    var minV = all.reduce((a, b) => a < b ? a : b);
    var maxV = all.reduce((a, b) => a > b ? a : b);
    if (minV > 0 && format != MetricFormat.percent) minV = 0;
    if (maxV == minV) {
      maxV += 1;
      minV -= 1;
    }
    double y(double v) => top + h - (v - minV) / (maxV - minV) * h;
    double x(int i) =>
        left + (points.length == 1 ? w / 2 : i * w / (points.length - 1));

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    final style = TextStyle(color: text, fontSize: 10);
    for (var g = 0; g <= 3; g++) {
      final v = minV + (maxV - minV) * g / 3;
      final gy = y(v);
      canvas.drawLine(Offset(left, gy), Offset(left + w, gy), gridPaint);
      final tp = TextPainter(
          text: TextSpan(text: formatMetric(format, v), style: style),
          textDirection: TextDirection.ltr)
        ..layout(maxWidth: left - 4);
      tp.paint(canvas, Offset(left - tp.width - 4, gy - tp.height / 2));
    }
    if (minV < 0 && maxV > 0) {
      canvas.drawLine(Offset(left, y(0)), Offset(left + w, y(0)),
          Paint()
            ..color = text
            ..strokeWidth = 1);
    }
    for (var i = 0; i < points.length; i++) {
      final tp = TextPainter(
          text: TextSpan(text: points[i].$1, style: style),
          textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(canvas, Offset(x(i) - tp.width / 2, size.height - bottom + 6));
    }

    void series(List<(String, double)> pts, Color c, {bool dashed = false}) {
      final paint = Paint()
        ..color = c
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke;
      final path = Path();
      for (var i = 0; i < pts.length && i < points.length; i++) {
        final o = Offset(x(i), y(pts[i].$2));
        if (i == 0) {
          path.moveTo(o.dx, o.dy);
        } else {
          path.lineTo(o.dx, o.dy);
        }
        canvas.drawCircle(o, 3.5, Paint()..color = c);
      }
      canvas.drawPath(path, paint);
    }

    if (comparison != null) series(comparison!, line2);
    series(points, line);
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) =>
      old.points != points || old.comparison != comparison;
}
