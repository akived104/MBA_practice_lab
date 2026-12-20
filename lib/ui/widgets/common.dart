import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/format.dart';
import '../../data/app_store.dart';
import '../../engine/engine.dart';

String formatMetric(MetricFormat f, num v) {
  switch (f) {
    case MetricFormat.lakh:
      return formatLakh(v);
    case MetricFormat.crore:
      return formatCrore(v);
    case MetricFormat.units:
      return formatUnits(v);
    case MetricFormat.percent:
      return formatPercent(v);
    case MetricFormat.number:
      return v == v.roundToDouble() ? formatInt(v) : v.toStringAsFixed(1);
    case MetricFormat.weeks:
      return '${v.toStringAsFixed(1)} wk';
    case MetricFormat.rupees:
      return formatRupees(v);
    case MetricFormat.score:
      return '${v.round()}/100';
  }
}

/// Formats a decision value for display (sliders use the spec's format).
String formatDecision(DecisionSpec spec, Object? value) {
  switch (spec.kind) {
    case DecisionKind.toggle:
      return value == true ? 'Yes' : 'No';
    case DecisionKind.choice:
      return spec.options
          .firstWhere((o) => o.value == value,
              orElse: () => ChoiceOption('$value', '$value'))
          .label;
    case DecisionKind.slider:
      final v = value is num ? value : 0;
      if (spec.unit.isNotEmpty) {
        final n = v == v.roundToDouble() ? formatInt(v) : v.toStringAsFixed(1);
        return '$n${spec.unit}';
      }
      return formatMetric(spec.format, v);
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    this.title,
    this.subtitle,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  final String? title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(title!, style: t.textTheme.titleMedium),
                          ),
                          if (subtitle != null)
                            Text(subtitle!,
                                style: t.textTheme.bodySmall?.copyWith(
                                    color: t.colorScheme.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    ?trailing,
                  ],
                ),
              ),
            child,
          ],
        ),
      ),
    );
  }
}

class SimulatedBadge extends StatelessWidget {
  const SimulatedBadge({super.key, this.label = 'SIMULATED'});
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Simulated work, not real business experience',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: c.tertiaryContainer,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: c.onTertiaryContainer)),
      ),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.icon, this.color});
  final String text;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color ?? c.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14),
            const SizedBox(width: 4),
          ],
          Text(text, style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }
}

class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: LayoutBuilder(builder: (context, c) {
        final narrow = c.maxWidth < 420;
        final labelW = Text(label,
            style: t.labelLarge?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant));
        final valueW = Text(value, style: t.bodyMedium);
        if (narrow) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [labelW, valueW]);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 160, child: labelW),
            Expanded(child: valueW),
          ],
        );
      }),
    );
  }
}

class BulletList extends StatelessWidget {
  const BulletList(this.items, {super.key, this.icon});
  final List<String> items;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final i in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2, right: 8),
                  child: icon != null
                      ? Icon(icon, size: 16)
                      : const Text('•'),
                ),
                Expanded(child: Text(i)),
              ],
            ),
          ),
      ],
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState(
      {super.key, required this.icon, required this.title, this.message, this.action});
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: t.colorScheme.outline),
            const SizedBox(height: 12),
            Text(title, style: t.textTheme.titleMedium, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(message!,
                  style: t.textTheme.bodyMedium
                      ?.copyWith(color: t.colorScheme.onSurfaceVariant),
                  textAlign: TextAlign.center),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

/// Constrains page content to a readable width on large screens.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.maxWidth = 960});
  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: children,
        ),
      ),
    );
  }
}

class FeedbackTile extends StatelessWidget {
  const FeedbackTile(
      {super.key, required this.text, required this.icon, this.onChallenge});
  final String text;
  final IconData icon;
  final VoidCallback? onChallenge;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2, right: 10),
            child: Icon(icon, size: 18),
          ),
          Expanded(child: Text(text)),
          if (onChallenge != null)
            IconButton(
              tooltip: 'Challenge this feedback',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.flag_outlined, size: 18),
              onPressed: onChallenge,
            ),
        ],
      ),
    );
  }
}

class DataTableView extends StatelessWidget {
  const DataTableView(this.rows, {super.key});

  /// First row is the header.
  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowHeight: 40,
        dataRowMinHeight: 36,
        dataRowMaxHeight: 48,
        columns: [
          for (final h in rows.first) DataColumn(label: Text(h)),
        ],
        rows: [
          for (final r in rows.skip(1))
            DataRow(cells: [
              for (var i = 0; i < rows.first.length; i++)
                DataCell(Text(i < r.length ? r[i] : '')),
            ]),
        ],
      ),
    );
  }
}

void showMessage(BuildContext context, String message, {bool error = false}) {
  final c = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? c.error : null,
      behavior: SnackBarBehavior.floating,
    ));
}

Future<bool> confirm(BuildContext context,
    {required String title,
    required String message,
    String confirmLabel = 'Confirm',
    bool destructive = false}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Text(message)),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel')),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error,
                  foregroundColor: Theme.of(ctx).colorScheme.onError)
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Runs an async store action and reports [SubmissionException]s.
Future<T?> guarded<T>(BuildContext context, Future<T> Function() action) async {
  try {
    return await action();
  } on SubmissionException catch (e) {
    if (context.mounted) showMessage(context, e.message, error: true);
  } catch (e) {
    if (context.mounted) {
      showMessage(context, 'Something went wrong: $e', error: true);
    }
  }
  return null;
}

Future<void> showTextExport(BuildContext context,
    {required String title, required String text}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 640,
        child: SingleChildScrollView(
          child: SelectableText(text,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (ctx.mounted) {
              Navigator.pop(ctx);
              showMessage(context, 'Copied to clipboard');
            }
          },
          child: const Text('Copy'),
        ),
        FilledButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
      ],
    ),
  );
}

/// A text field that keeps its own controller and reports changes.
class JournalField extends StatefulWidget {
  const JournalField({
    super.key,
    required this.label,
    required this.initial,
    required this.onChanged,
    this.hint,
    this.maxLines = 3,
    this.minLines = 1,
    this.maxLength,
    this.showWordCount = false,
    this.enabled = true,
  });
  final String label;
  final String initial;
  final ValueChanged<String> onChanged;
  final String? hint;
  final int maxLines;
  final int minLines;
  final int? maxLength;
  final bool showWordCount;
  final bool enabled;

  @override
  State<JournalField> createState() => _JournalFieldState();
}

class _JournalFieldState extends State<JournalField> {
  late final TextEditingController _c =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: _c,
        enabled: widget.enabled,
        minLines: widget.minLines,
        maxLines: widget.maxLines,
        maxLength: widget.maxLength,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          alignLabelWithHint: true,
          border: const OutlineInputBorder(),
          helperText:
              widget.showWordCount ? '${wordCount(_c.text)} words' : null,
        ),
        onChanged: (v) {
          widget.onChanged(v);
          if (widget.showWordCount) setState(() {});
        },
      ),
    );
  }
}
