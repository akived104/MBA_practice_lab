import 'package:flutter/material.dart';

/// The app's tagline, used on the welcome screens.
const brandTagline = 'Make the call. See the consequences.';

/// The pitch under the tagline.
const brandPitch =
    'Ten business simulations and an AI coach that questions '
    'your reasoning, so you can practise MBA decisions before they count.';

/// The three things the app does, with icons.
const brandHighlights = <(IconData, String)>[
  (
    Icons.insights,
    '10 simulations across finance, marketing, operations, '
        'strategy and people',
  ),
  (
    Icons.psychology_alt_outlined,
    'An AI coach that debriefs, drills and '
        'plans your next practice',
  ),
  (
    Icons.groups_2_outlined,
    'Defend your decisions to a CFO, CMO, COO and '
        'CEO in the Boardroom Challenge',
  ),
];

/// The logo mark: a rounded tile with a rising chart.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 44, this.onDark = false});
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: onDark ? Colors.white.withValues(alpha: 0.16) : s.primary,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Icon(
        Icons.trending_up,
        size: size * 0.6,
        color: onDark ? Colors.white : s.onPrimary,
      ),
    );
  }
}

/// The gradient behind hero panels. Plain primary in high contrast.
BoxDecoration brandDecoration(BuildContext context, {double radius = 20}) {
  final t = Theme.of(context);
  final s = t.colorScheme;
  final plain =
      s.primary == Colors.black ||
      s.primary == Colors.white ||
      MediaQuery.of(context).highContrast;
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    color: s.primary,
    gradient: plain
        ? null
        : const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0E2A47), Color(0xFF1F5F8B), Color(0xFF1C8C84)],
          ),
  );
}

/// A hero panel: logo, title, tagline, pitch and highlights on the brand
/// gradient. [compact] drops the highlights, for small screens.
class BrandHero extends StatelessWidget {
  const BrandHero({super.key, this.compact = false, this.radius = 20});
  final bool compact;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    const on = Colors.white;
    return Container(
      decoration: brandDecoration(context, radius: radius),
      padding: EdgeInsets.all(compact ? 20 : 36),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: on),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                BrandMark(size: compact ? 36 : 44, onDark: true),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    'MBA Practice Lab',
                    style: t.textTheme.titleLarge?.copyWith(
                      color: on,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: compact ? 16 : 40),
            Text(
              brandTagline,
              style:
                  (compact
                          ? t.textTheme.headlineSmall
                          : t.textTheme.displaySmall)
                      ?.copyWith(
                        color: on,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                      ),
            ),
            if (!compact) ...[
              const SizedBox(height: 12),
              Text(
                brandPitch,
                style: t.textTheme.bodyLarge?.copyWith(
                  color: on.withValues(alpha: 0.88),
                ),
              ),
              const SizedBox(height: 28),
              for (final (icon, text) in brandHighlights)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: on.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(icon, size: 18, color: on),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          text,
                          style: t.textTheme.bodyMedium?.copyWith(
                            color: on.withValues(alpha: 0.92),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
