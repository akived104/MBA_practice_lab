/// Formatting helpers used across the app.
///
/// Money is stored internally in rupees (as doubles) and displayed in the
/// Indian lakh convention, which is what the scenario briefs use.
library;

const double lakh = 100000;

String formatLakh(num rupees, {int decimals = 1}) {
  final v = rupees / lakh;
  final sign = v < 0 ? '−' : '';
  return '$sign₹${v.abs().toStringAsFixed(decimals)} L';
}

const double crore = 10000000;

String formatCrore(num rupees, {int decimals = 2}) {
  final v = rupees / crore;
  final sign = v < 0 ? '−' : '';
  return '$sign₹${v.abs().toStringAsFixed(decimals)} Cr';
}

String formatRupees(num rupees) {
  final negative = rupees < 0;
  final digits = rupees.abs().round().toString();
  // Indian grouping: last three digits, then groups of two.
  String grouped;
  if (digits.length <= 3) {
    grouped = digits;
  } else {
    final last3 = digits.substring(digits.length - 3);
    var rest = digits.substring(0, digits.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    grouped = '${parts.join(',')},$last3';
  }
  return '${negative ? '−' : ''}₹$grouped';
}

String formatUnits(num units) {
  final s = formatRupees(units).replaceFirst('₹', '');
  return '$s units';
}

String formatInt(num v) => formatRupees(v).replaceFirst('₹', '');

String formatPercent(num fraction, {int decimals = 1}) =>
    '${(fraction * 100).toStringAsFixed(decimals)}%';

String formatSigned(num v, String Function(num) f) =>
    v > 0 ? '+${f(v)}' : f(v);

String formatDate(DateTime d) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];
  return '${d.day} ${months[d.month - 1]} ${d.year}';
}

String formatDateTime(DateTime d) {
  final h = d.hour.toString().padLeft(2, '0');
  final m = d.minute.toString().padLeft(2, '0');
  return '${formatDate(d)}, $h:$m';
}

int wordCount(String text) =>
    text.trim().isEmpty ? 0 : text.trim().split(RegExp(r'\s+')).length;
