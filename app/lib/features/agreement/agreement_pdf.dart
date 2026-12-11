import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/format.dart';
import '../../data/models.dart';
import 'agreement_fill.dart';

const _navy = PdfColor.fromInt(0xFF0B3A6E);
const _navySoft = PdfColor.fromInt(0xFFE8EEF7);
const _orange = PdfColor.fromInt(0xFFF07A1A);
const _ink = PdfColor.fromInt(0xFF0F1B2D);
const _muted = PdfColor.fromInt(0xFF5B6778);
const _line = PdfColor.fromInt(0xFFE3E8F0);
const _zebra = PdfColor.fromInt(0xFFF7F9FC);

/// يبني اتفاقية المساهمة من القالب ببيانات المساهمة (A4، عربي)
Future<Uint8List> buildAgreementPdf({
  required AgreementTemplate template,
  required Contribution contribution,
  Investor? investor,
  List<ScheduleItem> schedule = const [],
  bool sample = false,
}) async {
  final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/IBMPlexSansArabic-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/IBMPlexSansArabic-Bold.ttf'));
  final logo = pw.MemoryImage((await rootBundle.load('assets/brand/afnaar_mark.png')).buffer.asUint8List());

  final values = agreementValues(contribution, investor, schedule);
  String f(String? s) => fillAgreement(s ?? '', values);
  final ref = contribution.id.length >= 8 ? contribution.id.substring(0, 8).toUpperCase() : contribution.id;

  pw.TextStyle st(double size, {bool b = false, PdfColor color = _ink, double? height}) => pw.TextStyle(
      fontSize: size, fontWeight: b ? pw.FontWeight.bold : pw.FontWeight.normal, color: color, lineSpacing: height);

  pw.Widget signature(String party, String name, {String? capacity}) => pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(6)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(party, style: st(11, b: true, color: _navy)),
            pw.SizedBox(height: 8),
            pw.Text('الاسم: $name', style: st(9.5)),
            if (capacity != null) ...[
              pw.SizedBox(height: 4),
              pw.Text(capacity, style: st(8.5, color: _muted)),
            ],
            pw.SizedBox(height: 18),
            pw.Text('التوقيع: ............................', style: st(9.5)),
            pw.SizedBox(height: 14),
            pw.Text('التاريخ: ............................', style: st(9.5)),
          ]),
        ),
      );

  final doc = pw.Document(title: f(template.title), author: companyName);
  doc.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.fromLTRB(40, 34, 40, 34),
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        buildBackground: (ctx) => pw.FullPage(
          ignoreMargins: true,
          child: pw.Column(children: [
            pw.Container(height: 5, color: _navy),
            pw.Container(height: 2, color: _orange),
            pw.Spacer(),
            if (sample)
              pw.Center(
                child: pw.Transform.rotate(
                  angle: 0.5,
                  child: pw.Text('نموذج للمعاينة',
                      style: pw.TextStyle(fontSize: 60, color: PdfColor.fromInt(0x14000000), font: bold)),
                ),
              ),
            if (sample) pw.Spacer(),
          ]),
        ),
      ),
      footer: (ctx) => pw.Container(
        padding: const pw.EdgeInsets.only(top: 8),
        decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _line))),
        child: pw.Row(children: [
          pw.Text('$companyName · مرجع $ref', style: st(7.5, color: _muted)),
          pw.Spacer(),
          pw.Text('صفحة ${ctx.pageNumber} من ${ctx.pagesCount}', style: st(7.5, color: _muted)),
        ]),
      ),
      build: (ctx) => [
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
          pw.Image(logo, width: 64),
          pw.SizedBox(width: 12),
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(companyName, style: st(9, color: _muted)),
              pw.Text(f(template.title), style: st(20, b: true, color: _navy)),
            ]),
          ),
          pw.Container(
            padding: const pw.EdgeInsets.fromLTRB(10, 6, 10, 6),
            decoration: pw.BoxDecoration(color: _navySoft, borderRadius: pw.BorderRadius.circular(6)),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('رقم المرجع', style: st(7.5, color: _muted)),
              pw.Text(ref, style: st(10, b: true)),
            ]),
          ),
        ]),
        pw.SizedBox(height: 18),
        if ((template.intro ?? '').trim().isNotEmpty) ...[
          pw.Text(f(template.intro), style: st(11, height: 4), textAlign: pw.TextAlign.justify),
          pw.SizedBox(height: 12),
        ],
        for (var i = 0; i < template.clauses.length; i++) ...[
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 8, bottom: 4),
            child: pw.Row(children: [
              pw.Container(width: 3, height: 13, color: _orange),
              pw.SizedBox(width: 6),
              pw.Text(
                template.clauses[i].title.trim().isEmpty
                    ? clauseOrdinal(i)
                    : '${clauseOrdinal(i)}: ${f(template.clauses[i].title)}',
                style: st(11.5, b: true, color: _navy),
              ),
            ]),
          ),
          pw.Text(f(template.clauses[i].body), style: st(10.5, height: 4), textAlign: pw.TextAlign.justify),
        ],
        if ((template.closing ?? '').trim().isNotEmpty) ...[
          pw.SizedBox(height: 14),
          pw.Text(f(template.closing), style: st(10.5, height: 4)),
        ],
        pw.SizedBox(height: 22),
        pw.Row(children: [
          signature('الطرف الأول', companySignatory, capacity: 'ممثلاً عن $companyName'),
          pw.SizedBox(width: 14),
          signature('الطرف الثاني', values['اسم_المساهم']!),
        ]),
        if (schedule.isNotEmpty) ...[
          pw.SizedBox(height: 22),
          pw.Row(children: [
            pw.Container(width: 3, height: 13, color: _orange),
            pw.SizedBox(width: 6),
            pw.Text('ملحق: جدول الدفعات', style: st(11.5, b: true, color: _navy)),
          ]),
          pw.SizedBox(height: 8),
          pw.Container(
            color: _navy,
            padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: pw.Row(children: [
              pw.Expanded(flex: 1, child: pw.Text('#', style: st(9, b: true, color: PdfColors.white))),
              pw.Expanded(flex: 3, child: pw.Text('تاريخ الاستحقاق', style: st(9, b: true, color: PdfColors.white))),
              pw.Expanded(flex: 3, child: pw.Text('المبلغ (ر.س)', style: st(9, b: true, color: PdfColors.white))),
              pw.Expanded(flex: 3, child: pw.Text('منه رأس مال', style: st(9, b: true, color: PdfColors.white))),
              pw.Expanded(flex: 3, child: pw.Text('منه عائد', style: st(9, b: true, color: PdfColors.white))),
            ]),
          ),
          for (var r = 0; r < schedule.length; r++)
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              decoration: pw.BoxDecoration(
                color: r.isOdd ? _zebra : PdfColors.white,
                border: const pw.Border(bottom: pw.BorderSide(color: _line, width: 0.6)),
              ),
              child: pw.Row(children: [
                pw.Expanded(flex: 1, child: pw.Text('${schedule[r].seq}', style: st(9))),
                pw.Expanded(flex: 3, child: pw.Text(date(schedule[r].dueDate), style: st(9))),
                pw.Expanded(flex: 3, child: pw.Text(money(schedule[r].amount), style: st(9, b: true))),
                pw.Expanded(flex: 3, child: pw.Text(money(schedule[r].principalPart), style: st(9))),
                pw.Expanded(flex: 3, child: pw.Text(money(schedule[r].returnPart), style: st(9))),
              ]),
            ),
          pw.Container(
            color: _navySoft,
            padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: pw.Row(children: [
              pw.Expanded(flex: 4, child: pw.Text('الإجمالي', style: st(9, b: true))),
              pw.Expanded(
                  flex: 3,
                  child: pw.Text(money(schedule.fold<double>(0, (s, x) => s + x.amount)), style: st(9, b: true))),
              pw.Expanded(flex: 6, child: pw.SizedBox()),
            ]),
          ),
        ],
      ],
    ),
  );
  return doc.save();
}

/// مساهمة تجريبية لمعاينة القالب
Contribution sampleContribution() => Contribution(
      id: 'SAMPLE00',
      investorId: 'sample',
      investorName: 'اسم المساهم',
      amount: 100000,
      startDate: DateTime(2026, 1, 10),
      returnRate: 12,
      durationMonths: 12,
      maturityDate: DateTime(2027, 1, 10),
      returnAmount: 12000,
      totalDue: 112000,
      status: 'pending',
      paid: 0,
      paymentFrequency: 'quarterly',
      installments: 4,
    );
