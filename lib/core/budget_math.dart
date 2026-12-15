/// Money in integer hundredths, percents in hundredths of a percent.
/// Exact integer arithmetic.
library;

/// Arabic-Indic digits and the Arabic decimal and thousands separators are
/// accepted as well as Latin ones: a user typing ٣٠٠٠٫٠٠ must not be told the
/// amount is invalid because the app only understands Latin digits.
String _normalize(String text) {
  final mapped = text.split('').map((c) {
    final i = '٠١٢٣٤٥٦٧٨٩'.indexOf(c);
    if (i >= 0) return '$i';
    if (c == '\u066B' || c == '\u060C') return '.';
    return c;
  }).join();
  return mapped.replaceAll('\u066C', '');
}

int parseMoney(String text) {
  var s = _normalize(text.trim());
  // Thousands grouping as the app itself writes it (1,500.00) must parse
  // back: edit dialogs pre-fill the grouped figure, and refusing it made
  // every amount of 1,000 or more uneditable in English. A comma followed
  // by exactly three digits in a grouped pattern is grouping; a comma with
  // one or two digits after it stays a decimal comma (1234,56).
  if (RegExp(r'^\d{1,3}(,\d{3})+(\.\d{1,2})?$').hasMatch(s)) {
    s = s.replaceAll(',', '');
  } else {
    s = s.replaceAll(',', '.');
  }
  if (!RegExp(r'^\d{1,7}(\.\d{1,2})?$').hasMatch(s)) {
    throw ArgumentError('Two decimals');
  }
  final parts = s.split('.');
  return int.parse(parts[0]) * 100 +
      (parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0')));
}

/// Percent as hundredths of a percent: 12.5 -> 1250. Range 0 to 100.
int parsePercent(String text) {
  final s = _normalize(text.trim()).replaceAll(',', '.');
  if (!RegExp(r'^\d{1,3}(\.\d{1,2})?$').hasMatch(s)) {
    throw ArgumentError('Two decimals');
  }
  final parts = s.split('.');
  final n =
      int.parse(parts[0]) * 100 +
      (parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0')));
  if (n > 10000) {
    throw ArgumentError('Range');
  }
  return n;
}

String money(int cents) {
  // Sign handled separately: -50 hundredths is -0.50, and truncating
  // division alone would print it as a positive 0.50.
  final sign = cents < 0 ? '-' : '';
  final abs = cents < 0 ? -cents : cents;
  return '$sign${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
}

int _share(int incomeCents, int pct100) =>
    (incomeCents * pct100 + 5000) ~/ 10000;

class BudgetResult {
  const BudgetResult(
    this.needsCents,
    this.wantsCents,
    this.savingsCents,
    this.sumCents,
    this.yearlySavingsCents,
  );
  final int needsCents, wantsCents, savingsCents;
  final int sumCents; // sum of the three rounded shares
  final int yearlySavingsCents;
}

/// The three percents must sum to exactly 100 (10,000 hundredths).
BudgetResult budget(int incomeCents, int needs, int wants, int savings) {
  if (incomeCents <= 0 ||
      needs < 0 ||
      wants < 0 ||
      savings < 0 ||
      needs + wants + savings != 10000) {
    throw ArgumentError('Inputs');
  }
  final n = _share(incomeCents, needs);
  final w = _share(incomeCents, wants);
  final s = _share(incomeCents, savings);
  return BudgetResult(n, w, s, n + w + s, s * 12);
}
