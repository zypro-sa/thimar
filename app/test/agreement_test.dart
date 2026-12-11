import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:thimar/core/arabic_words.dart';
import 'package:thimar/data/models.dart';
import 'package:thimar/features/agreement/agreement_fill.dart';
import 'package:thimar/features/agreement/agreement_pdf.dart';
import 'package:thimar/features/agreement/contract_snapshot.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('كتابة المبالغ بالحروف', () {
    test('أعداد شائعة', () {
      expect(integerToArabicWords(100000), 'مائة ألف');
      expect(integerToArabicWords(2000), 'ألفان');
      expect(integerToArabicWords(5000), 'خمسة آلاف');
      expect(integerToArabicWords(150000), 'مائة وخمسون ألفاً');
      expect(integerToArabicWords(1250000), 'مليون ومائتان وخمسون ألفاً');
      expect(integerToArabicWords(12345), 'اثنا عشر ألفاً وثلاثمائة وخمسة وأربعون');
    });
    test('الريال والهللة', () {
      expect(amountToArabicWords(100000), 'مائة ألف ريال سعودي');
      expect(amountToArabicWords(10.5), 'عشرة ريال سعودي وخمسون هللة');
    });
  });

  group('تعبئة القالب', () {
    final c = sampleContribution();
    final inv = Investor(id: 'x', fullName: 'محمد عبدالله', phone: '0500000000',
        nationality: 'سعودي', residence: 'محافظة الجبيل', nationalId: '1000000001');
    final schedule = ScheduleCalc.build(
      amount: c.amount, rate: c.returnRate, start: c.startDate, months: c.durationMonths,
      frequency: c.paymentFrequency, method: c.payoutMethod,
    );
    final values = agreementValues(c, inv, schedule, today: DateTime(2026, 12, 6));

    test('تستبدل المتغيرات ببيانات المساهمة', () {
      final out = fillAgreement('بين {{اسم_المؤسسة}} و{{ اسم_المساهم }} بمبلغ {{مبلغ_المساهمة_كتابة}}', values);
      expect(out, contains('محمد عبدالله'));
      expect(out, contains(companyName));
      expect(out, contains('مائة ألف ريال سعودي'));
      expect(out, isNot(contains('{{')));
    });

    test('بيانات الهوية', () {
      expect(fillAgreement('{{جنسية_المساهم}} - {{إقامة_المساهم}} - {{هوية_المساهم}}', values),
          'سعودي - محافظة الجبيل - 1000000001');
    });

    test('المتغير غير المعروف يبقى كما هو ويُكتشف', () {
      expect(fillAgreement('{{غير_موجود}}', values), '{{غير_موجود}}');
      expect(unknownVariables('{{اسم_المساهم}} {{غير_موجود}}'), ['غير_موجود']);
    });

    test('القيمة الناقصة تُكتب نقاطاً للتعبئة اليدوية', () {
      expect(fillAgreement('{{آيبان_المساهم}}', values), isNot(contains('{{')));
      expect(fillAgreement('{{آيبان_المساهم}}', values).contains('.'), isTrue);
    });

    test('رقم العقد', () {
      expect(fillAgreement('{{رقم_العقد}}', values), c.contractRef);
      expect(Contribution(id: 'abcdef123456', investorId: 'x', investorName: 'x', amount: 1, startDate: DateTime(2026),
              returnRate: 1, durationMonths: 1, maturityDate: DateTime(2026, 2), returnAmount: 0, totalDue: 1,
              status: 'active', paid: 0, contractNo: '2026-0007')
          .contractRef, '2026-0007');
    });

    test('ترقيم البنود', () {
      expect(clauseOrdinal(0), 'البند الأول');
      expect(clauseOrdinal(2), 'البند الثالث');
    });
  });

  test('يُنشئ PDF الاتفاقية', () async {
    final c = sampleContribution();
    final schedule = ScheduleCalc.build(
      amount: c.amount, rate: c.returnRate, start: c.startDate, months: c.durationMonths,
      frequency: c.paymentFrequency, method: c.payoutMethod,
    );
    final bytes = await buildAgreementPdf(
      template: AgreementTemplate(
        title: 'اتفاقية مساهمة',
        intro: 'أبرمت هذه الاتفاقية بتاريخ {{تاريخ_الاتفاقية}} بين {{اسم_المؤسسة}} (طرف أول) و{{اسم_المساهم}} (طرف ثانٍ).',
        clauses: [
          AgreementClause('مبلغ المساهمة', 'يساهم الطرف الثاني بمبلغ {{مبلغ_المساهمة}} ({{مبلغ_المساهمة_كتابة}}).'),
          AgreementClause('العائد', 'نسبة عائد سنوية {{نسبة_العائد}} وقيمة العائد {{قيمة_العائد}}.'),
          AgreementClause('السداد', 'يُسدَّد المستحق {{طريقة_السداد}} على {{عدد_الدفعات}} دفعات أولها {{تاريخ_أول_دفعة}}.'),
        ],
        closing: 'حُررت من نسختين بيد كل طرف نسخة.',
      ),
      contribution: c,
      investor: Investor(id: 'x', fullName: 'محمد عبدالله', bankName: 'البنك الأهلي', iban: 'SA0000000000000000000000'),
      schedule: schedule,
    );
    expect(bytes.length, greaterThan(1000));
    final out = File('build/agreement_sample.pdf');
    await out.create(recursive: true);
    await out.writeAsBytes(bytes);
  });

  test('قالب العقد الفعلي: شهري وربع سنوي ودفعة واحدة', () async {
    final tpl = AgreementTemplate.fromMap(
        jsonDecode(File('test/fixtures/agreement_template.json').readAsStringSync()) as Map<String, dynamic>);
    final inv = Investor(id: 'x', fullName: 'عبدالله بن محمد بن سعد الأحمد', phone: '0500000000', email: 'a@example.com',
        nationality: 'سعودي', residence: 'محافظة الجبيل، المنطقة الشرقية', nationalId: '1000000001');
    for (final (name, freq, months) in [('quarterly', 'quarterly', 24), ('monthly', 'monthly', 12), ('maturity', 'maturity', 12)]) {
      final base = sampleContribution();
      final c = Contribution(
        id: 'ABCDEF12', investorId: 'x', investorName: inv.fullName, amount: 500000, startDate: base.startDate,
        returnRate: 12, durationMonths: months, maturityDate: DateTime(2026, 1 + months, 10),
        returnAmount: 500000 * 0.12 * months / 12, totalDue: 500000 + 500000 * 0.12 * months / 12,
        status: 'pending', paid: 0, paymentFrequency: freq,
      );
      final schedule = ScheduleCalc.build(
        amount: c.amount, rate: c.returnRate, start: c.startDate, months: c.durationMonths,
        frequency: c.paymentFrequency, method: c.payoutMethod,
      );
      final bytes = await buildAgreementPdf(template: tpl, contribution: c, investor: inv, schedule: schedule);
      expect(bytes.length, greaterThan(1000));
      final out = File('build/contract_$name.pdf');
      await out.create(recursive: true);
      await out.writeAsBytes(bytes);
      final pages = RegExp(r'/Type\s*/Page[^s]').allMatches(latin1.decode(bytes)).length;
      // يظهر في ملخص الفحص الآلي
      // ignore: avoid_print
      print('::notice title=contract_$name::pages=$pages schedule=${schedule.length}');
    }
  });

  group('التوقيع الإلكتروني', () {
    final tpl = AgreementTemplate.fromMap(
        jsonDecode(File('test/fixtures/agreement_template.json').readAsStringSync()) as Map<String, dynamic>);
    final c = sampleContribution();
    final schedule = ScheduleCalc.build(
      amount: c.amount, rate: c.returnRate, start: c.startDate, months: c.durationMonths,
      frequency: c.paymentFrequency, method: c.payoutMethod,
    );
    final snap = ContractSnapshot.fromTemplate(tpl, c, Investor(id: 'x', fullName: 'محمد عبدالله'), schedule,
        today: DateTime(2026, 12, 11));

    test('البصمة ثابتة بعد الحفظ والاسترجاع مهما تغيّر ترتيب المفاتيح', () {
      final m = snap.toMap();
      final shuffled = Map<String, dynamic>.fromEntries(m.entries.toList().reversed);
      final roundTrip = ContractSnapshot.fromMap(jsonDecode(jsonEncode(shuffled)) as Map<String, dynamic>);
      expect(roundTrip.hash, snap.hash);
      expect(snap.hash.length, 64);
      expect(snap.intro, isNot(contains('{{')));
    });

    test('أي تعديل في النص يغيّر البصمة', () {
      final m = snap.toMap();
      (m['clauses'] as List)[4] = {'title': 'الأرباح', 'body': 'نص معدّل'};
      expect(ContractSnapshot.fromMap(m).hash, isNot(snap.hash));
    });

    test('PDF موقّع من الطرفين', () async {
      const png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';
      final sigs = [
        ContractSignature(party: 'first', signerName: companySignatory, signedAt: DateTime(2026, 12, 11, 10),
            signaturePng: png, verification: 'password', contractHash: snap.hash, ip: '1.2.3.4'),
        ContractSignature(party: 'second', signerName: 'محمد عبدالله', signedAt: DateTime(2026, 12, 11, 11),
            signaturePng: png, verification: 'in_person', contractHash: snap.hash, inPerson: true, witnessName: 'خالد'),
      ];
      final bytes = await buildContractPdf(snap, signatures: sigs);
      expect(bytes.length, greaterThan(1000));
      await File('build/contract_signed.pdf').writeAsBytes(bytes);
    });
  });
}
