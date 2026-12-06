import 'package:flutter_test/flutter_test.dart';
import 'package:thimar/core/format.dart';
import 'package:thimar/core/permissions.dart';
import 'package:thimar/data/models.dart';

void main() {
  test('مثال التصميم: 100,000 بنسبة 12% لمدة 12 شهراً', () {
    final c = ContributionCalc(amount: 100000, rate: 12, start: DateTime(2025, 12, 10), months: 12);
    expect(c.returnAmount, 12000);
    expect(c.total, 112000);
    expect(c.maturity, DateTime(2026, 12, 10));
  });

  test('إضافة الأشهر مثل PostgreSQL عند نهاية الشهر', () {
    expect(addMonths(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 28));
    expect(addMonths(DateTime(2024, 1, 31), 1), DateTime(2024, 2, 29));
    expect(addMonths(DateTime(2026, 8, 31), 18), DateTime(2028, 2, 29));
    expect(addMonths(DateTime(2026, 11, 15), 2), DateTime(2027, 1, 15));
  });

  test('النسبة سنوية: تُحسب حسب المدة', () {
    expect(ContributionCalc(amount: 100000, rate: 12, start: DateTime(2026, 1, 1), months: 6).returnAmount, 6000);
    expect(ContributionCalc(amount: 100000, rate: 12, start: DateTime(2026, 1, 1), months: 18).total, 118000);
    expect(ContributionCalc(amount: 100000, rate: 12, start: DateTime(2026, 1, 1), months: 24).returnAmount, 24000);
  });

  test('تقريب العائد لهللتين', () {
    final c = ContributionCalc(amount: 33333.33, rate: 7.5, start: DateTime(2026, 1, 1), months: 12);
    expect(c.returnAmount, 2500.0);
  });

  test('حالة المساهمة', () {
    Contribution make({required DateTime maturity, double paid = 0, String status = 'active'}) => Contribution(
          id: '1', investorId: 'i', investorName: 'x', amount: 100, startDate: DateTime(2025),
          returnRate: 10, durationMonths: 12, maturityDate: maturity, returnAmount: 10, totalDue: 110,
          status: status, paid: paid);
    final now = DateTime(2026, 12, 4);
    expect(make(maturity: DateTime(2026, 12, 10)).state(now), DueState.soon);
    expect(make(maturity: DateTime(2027, 6, 1)).state(now), DueState.active);
    expect(make(maturity: DateTime(2026, 11, 1)).state(now), DueState.overdue);
    expect(make(maturity: DateTime(2026, 11, 1), paid: 110).state(now), DueState.completed);
    expect(make(maturity: DateTime(2026, 12, 10)).stateLabel(now), 'بعد 6 أيام');
  });

  test('صيغ العربية', () {
    expect(months(6), '6 أشهر');
    expect(months(12), '12 شهراً');
    expect(daysLabel(2), 'بعد يومين');
    expect(daysLabel(-3), 'متأخر 3 أيام');
    expect(money(1250000), '1,250,000');
  });

  test('الصلاحيات: افتراضيات الأدوار والتخصيص', () {
    final owner = Profile(id: '1', role: 'owner');
    final manager = Profile(id: '2', role: 'manager');
    final employee = Profile(id: '3', role: 'employee', permissions: {'reports.view': true, 'payments.add': false});
    final investor = Profile(id: '4', role: 'investor');
    final off = Profile(id: '5', role: 'manager', isActive: false);
    expect(owner.can(Perm.teamEdit), true);
    expect(manager.can(Perm.contributionsAdd), true);
    expect(manager.can(Perm.teamEdit), false);
    expect(employee.can(Perm.paymentsView), true);
    expect(employee.can(Perm.paymentsAdd), false);
    expect(employee.can(Perm.reportsView), true);
    expect(employee.isCustomized(Perm.reportsView), true);
    expect(investor.can(Perm.investorsView), false);
    expect(off.can(Perm.investorsView), false);
  });

  group('جدول الدفعات (يطابق قاعدة البيانات)', () {
    List<double> amounts(List<ScheduleItem> l) => l.map((e) => e.amount).toList();
    final start = DateTime(2026, 1, 10);

    test('ربع سنوي: عائد دوري ورأس المال في النهاية', () {
      final l = ScheduleCalc.build(
          amount: 100000, rate: 12, start: start, months: 12, frequency: 'quarterly', method: 'periodic_return');
      expect(amounts(l), [3000, 3000, 3000, 103000]);
      expect(l.map((e) => e.dueDate).toList(),
          [DateTime(2026, 4, 10), DateTime(2026, 7, 10), DateTime(2026, 10, 10), DateTime(2027, 1, 10)]);
      expect(l.last.principalPart, 100000);
    });

    test('ربع سنوي: أقساط متساوية', () {
      final l = ScheduleCalc.build(amount: 100000, rate: 12, start: start, months: 12, frequency: 'quarterly', method: 'equal');
      expect(amounts(l), [28000, 28000, 28000, 28000]);
      expect(l.first.principalPart, 25000);
      expect(l.first.returnPart, 3000);
    });

    test('سنوي لمدة 18 شهراً: القسط الأخير أقصر', () {
      final l = ScheduleCalc.build(
          amount: 100000, rate: 12, start: start, months: 18, frequency: 'annual', method: 'periodic_return');
      expect(amounts(l), [12000, 106000]);
      expect(l.last.dueDate, DateTime(2027, 7, 10));
    });

    test('شهري من نهاية الشهر', () {
      final l = ScheduleCalc.build(
          amount: 100000, rate: 12, start: DateTime(2026, 1, 31), months: 12, frequency: 'monthly', method: 'periodic_return');
      expect(l.length, 12);
      expect(l.first.dueDate, DateTime(2026, 2, 28));
      expect(l.first.amount, 1000);
      expect(l.last.amount, 101000);
    });

    test('تاريخ أول دفعة مخصص', () {
      final l = ScheduleCalc.build(
          amount: 100000, rate: 12, start: start, months: 12, frequency: 'quarterly', method: 'periodic_return',
          firstDue: DateTime(2026, 3, 1));
      expect(amounts(l), [2000, 3000, 3000, 3000, 101000]);
      expect(l.last.dueDate, DateTime(2027, 1, 10));
    });

    test('المجموع يطابق الإجمالي دائماً', () {
      for (final f in ['monthly', 'quarterly', 'semiannual', 'annual', 'maturity']) {
        for (final m in ['periodic_return', 'equal']) {
          final l = ScheduleCalc.build(amount: 77777.77, rate: 9.5, start: start, months: 17, frequency: f, method: m);
          final total = ContributionCalc(amount: 77777.77, rate: 9.5, start: start, months: 17).total;
          expect(l.fold<double>(0, (s, e) => s + e.amount), closeTo(total, 0.001), reason: '$f/$m');
        }
      }
    });
  });
}
