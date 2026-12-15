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
