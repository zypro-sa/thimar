import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:thimar/data/models.dart';
import 'package:thimar/features/owner/reports_pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('يُنشئ تقرير PDF ببيانات تجريبية', () async {
    final now = DateTime.now();
    Contribution c(String id, String inv, String name, double amount, double rate, int months, DateTime start, double paid) {
      final ret = amount * rate / 100 * months / 12;
      return Contribution(
        id: id, investorId: inv, investorName: name, amount: amount, startDate: start, returnRate: rate,
        durationMonths: months, maturityDate: DateTime(start.year, start.month + months, start.day),
        returnAmount: ret, totalDue: amount + ret, status: 'active', paid: paid,
      );
    }

    final investors = [
      Investor(id: 'a', fullName: 'محمد عبدالله'),
      Investor(id: 'b', fullName: 'عبدالرحمن سالم'),
      Investor(id: 'c', fullName: 'فهد ناصر'),
    ];
    final contributions = [
      c('1', 'a', 'محمد عبدالله', 100000, 12, 12, DateTime(now.year - 1, now.month, now.day + 6), 28000),
      c('2', 'b', 'عبدالرحمن سالم', 150000, 12, 12, DateTime(now.year - 1, now.month + 1, 10), 112000),
      c('3', 'c', 'فهد ناصر', 200000, 12, 18, DateTime(now.year, now.month - 6, 15), 24000),
      c('4', 'a', 'محمد عبدالله', 50000, 10, 6, DateTime(now.year, now.month - 7, 1), 0),
    ];
    final payments = [
      Payment(id: 'p1', contributionId: '1', amount: 7000, paidOn: now, kind: 'return', method: 'bank_transfer'),
      Payment(id: 'p2', contributionId: '2', amount: 112000, paidOn: now, kind: 'partial', method: 'bank_transfer'),
      Payment(id: 'p3', contributionId: '3', amount: 24000, paidOn: now, kind: 'return', method: 'cash'),
    ];

    final bytes = await buildReportPdf(
      contributions: contributions,
      investors: investors,
      payments: payments,
      periodLabel: 'هذه السنة',
      started: [contributions[2]],
      preparedBy: 'المالك',
    );
    expect(bytes.length, greaterThan(1000));
    final out = File('build/report_sample.pdf');
    await out.create(recursive: true);
    await out.writeAsBytes(bytes);

    // كشف حساب مساهم واحد لفترة محددة
    final statement = await buildReportPdf(
      contributions: contributions.where((x) => x.investorId == 'a').toList(),
      investors: [investors[0]],
      payments: payments.where((x) => x.contributionId == '1').toList(),
      periodLabel: 'من 01/01/${now.year} إلى ${now.day}/${now.month}/${now.year}',
      investor: investors[0],
    );
    expect(statement.length, greaterThan(1000));
    await File('build/statement_sample.pdf').writeAsBytes(statement);
  });
}
