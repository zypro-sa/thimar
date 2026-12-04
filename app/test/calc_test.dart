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
}
