import 'package:intl/intl.dart';

final _money = NumberFormat('#,##0.##', 'en_US');

/// 100000 → 100,000
String money(num v) => _money.format(v);

/// 2026-12-10 → 10/12/2026
String date(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// تاريخ بصيغة قاعدة البيانات yyyy-mm-dd
String isoDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// 6 أشهر، 12 شهراً، شهر واحد
String months(int n) {
  if (n == 1) return 'شهر واحد';
  if (n == 2) return 'شهران';
  if (n >= 3 && n <= 10) return '$n أشهر';
  return '$n شهراً';
}

/// بعد 6 أيام، اليوم، متأخر 3 أيام
String daysLabel(int days) {
  if (days == 0) return 'اليوم';
  if (days == 1) return 'غداً';
  final n = days.abs();
  final String count;
  if (n == 1) {
    count = 'يوم واحد';
  } else if (n == 2) {
    count = 'يومين';
  } else if (n <= 10) {
    count = '$n أيام';
  } else {
    count = '$n يوماً';
  }
  return days > 0 ? 'بعد $count' : 'متأخر $count';
}

/// يضيف أشهراً لتاريخ بنفس طريقة PostgreSQL:
/// إذا لم يوجد اليوم في الشهر الناتج، يُؤخذ آخر يوم فيه (31 يناير + شهر = 28 فبراير).
DateTime addMonths(DateTime d, int m) {
  final total = d.year * 12 + (d.month - 1) + m;
  final y = total ~/ 12;
  final mo = total % 12 + 1;
  final lastDay = DateTime(y, mo + 1, 0).day;
  return DateTime(y, mo, d.day > lastDay ? lastDay : d.day);
}

/// أول حرف من الاسم لصورة المستخدم
String initial(String name) {
  final t = name.replaceAll(RegExp(r'[\[\]]'), '').trim();
  return t.isEmpty ? '؟' : String.fromCharCode(t.runes.first);
}
