import '../../core/arabic_words.dart';
import '../../core/format.dart';
import '../../data/models.dart';

const companyName = 'مؤسسة أفنار للعقارات والمقاولات';

/// من يوقّع عن المؤسسة في الاتفاقيات
const companySignatory = 'مبارك بن راشد بن علي الغنام';

/// المتغيرات المتاحة في قالب الاتفاقية، بالترتيب الذي يظهر في المحرر
const agreementVariables = {
  'رقم_العقد': 'رقم العقد',
  'تاريخ_الاتفاقية': 'تاريخ اليوم',
  'اسم_المؤسسة': 'اسم المؤسسة',
  'اسم_المساهم': 'اسم المساهم',
  'جوال_المساهم': 'جوال المساهم',
  'جنسية_المساهم': 'جنسية المساهم',
  'إقامة_المساهم': 'مكان إقامة المساهم',
  'هوية_المساهم': 'رقم هوية المساهم',
  'بريد_المساهم': 'بريد المساهم',
  'بنك_المساهم': 'بنك المساهم',
  'آيبان_المساهم': 'آيبان المساهم',
  'مبلغ_المساهمة': 'مبلغ المساهمة',
  'مبلغ_المساهمة_كتابة': 'المبلغ كتابةً',
  'تاريخ_المساهمة': 'تاريخ المساهمة',
  'مدة_المساهمة': 'مدة المساهمة',
  'تاريخ_الاستحقاق': 'تاريخ الاستحقاق',
  'نسبة_العائد': 'نسبة العائد السنوي',
  'قيمة_العائد': 'قيمة العائد',
  'الإجمالي_المستحق': 'الإجمالي المستحق',
  'طريقة_السداد': 'طريقة السداد',
  'عدد_الدفعات': 'عدد الدفعات',
  'تاريخ_أول_دفعة': 'تاريخ أول دفعة',
};

const _blank = '..................';

/// قيم المتغيرات لمساهمة معيّنة. الفارغ يُترك نقاطاً ليُكتب يدوياً.
Map<String, String> agreementValues(Contribution c, Investor? inv, List<ScheduleItem> schedule, {DateTime? today}) {
  String v(String? s) => (s == null || s.trim().isEmpty) ? _blank : s.trim();
  return {
    'رقم_العقد': c.contractRef,
    'تاريخ_الاتفاقية': date(today ?? DateTime.now()),
    'اسم_المؤسسة': companyName,
    'اسم_المساهم': v(inv?.fullName ?? c.investorName),
    'جوال_المساهم': v(inv?.phone),
    'جنسية_المساهم': v(inv?.nationality),
    'إقامة_المساهم': v(inv?.residence),
    'هوية_المساهم': v(inv?.nationalId),
    'بريد_المساهم': v(inv?.email),
    'بنك_المساهم': v(inv?.bankName),
    'آيبان_المساهم': v(inv?.iban),
    'مبلغ_المساهمة': money(c.amount),
    'مبلغ_المساهمة_كتابة': amountToArabicWords(c.amount),
    'تاريخ_المساهمة': date(c.startDate),
    'مدة_المساهمة': months(c.durationMonths),
    'تاريخ_الاستحقاق': date(c.maturityDate),
    'نسبة_العائد': money(c.returnRate),
    'قيمة_العائد': money(c.returnAmount),
    'الإجمالي_المستحق': money(c.totalDue),
    'طريقة_السداد': c.scheduleLabel,
    'عدد_الدفعات': '${schedule.isEmpty ? c.installments : schedule.length}',
    'تاريخ_أول_دفعة': schedule.isEmpty ? date(c.dueDate) : date(schedule.first.dueDate),
  };
}

final _var = RegExp(r'\{\{\s*([^{}]+?)\s*\}\}');

/// يستبدل {{متغير}} بقيمته. المتغير غير المعروف يُترك كما هو ليلاحظه المحرر.
String fillAgreement(String text, Map<String, String> values) =>
    text.replaceAllMapped(_var, (m) => values[m.group(1)!.trim()] ?? m.group(0)!);

/// المتغيرات غير المعروفة في نص (لتنبيه المحرر)
List<String> unknownVariables(String text) =>
    _var.allMatches(text).map((m) => m.group(1)!.trim()).where((k) => !agreementVariables.containsKey(k)).toSet().toList();

/// ترقيم البنود: البند الأول، الثاني...
String clauseOrdinal(int i) {
  const names = ['الأول', 'الثاني', 'الثالث', 'الرابع', 'الخامس', 'السادس', 'السابع', 'الثامن', 'التاسع', 'العاشر',
    'الحادي عشر', 'الثاني عشر', 'الثالث عشر', 'الرابع عشر', 'الخامس عشر'];
  return i < names.length ? 'البند ${names[i]}' : 'البند ${i + 1}';
}
