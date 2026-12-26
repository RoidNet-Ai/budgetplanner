import '../core/strings.dart';

/// The day and the month by name, in Latin digits (0-9), Arabic included. One place, so
/// every screen writes a date the same way.
String dateLabel(S s, DateTime d) {
  const monthsEn = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  const monthsAr = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];
  final day = s.digits(d.day);
  // A date is one unit: a non-breaking space keeps the day and its month
  // together when the line wraps.
  return s.rtl
      ? '$day\u00A0${monthsAr[d.month - 1]}'
      : '$day\u00A0${monthsEn[d.month - 1]}';
}

/// The same date in the shortest form the app writes, for a line that has to
/// fit a narrow card: "28 Dec". The full month name does not fit the next-bill
/// row at 800dp two-pane, and an unbreakable unit wider than its line is broken
/// by the text engine inside the word ("Decem / ber"), which is worse than a
/// shorter name.
String shortDateLabel(S s, DateTime d) {
  const monthsEn = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  const monthsAr = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ];
  final day = s.digits(d.day);
  return s.rtl
      ? '$day\u00A0${monthsAr[d.month - 1]}'
      : '$day\u00A0${monthsEn[d.month - 1]}';
}
