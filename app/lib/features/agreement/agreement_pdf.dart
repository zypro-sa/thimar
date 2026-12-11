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

/// كثافة التخطيط: تُجرَّب بالترتيب حتى يقل عدد الصفحات. الخط لا يقل عن 10 نقاط.
class _Density {
  const _Density(this.body, this.intro, this.line, this.clauseGap, this.gap, this.margin, this.row, this.logo);
  final double body, intro, line, clauseGap, gap, margin, row, logo;
}

const _densities = [
  _Density(10.5, 11, 4, 8, 18, 40, 5, 64),
  _Density(10.5, 10.5, 3, 6, 14, 36, 4.5, 58),
  _Density(10, 10, 2.2, 4, 11, 32, 3.5, 52),
  _Density(10, 10, 1.4, 3, 8, 28, 3, 46),
];

/// يبني اتفاقية المساهمة من القالب ببيانات المساهمة (A4، عربي).
/// يُضغط التباعد تلقائياً إن كان ذلك يقلل عدد الصفحات، حتى لا يبقى جزء صغير في صفحة مستقلة.
Future<Uint8List> buildAgreementPdf({
  required AgreementTemplate template,
  required Contribution contribution,
  Investor? investor,
  List<ScheduleItem> schedule = const [],
  bool sample = false,
}) async {
  final fonts = (
    pw.Font.ttf(await rootBundle.load('assets/fonts/IBMPlexSansArabic-Regular.ttf')),
    pw.Font.ttf(await rootBundle.load('assets/fonts/IBMPlexSansArabic-Bold.ttf')),
    pw.MemoryImage((await rootBundle.load('assets/brand/afnaar_mark.png')).buffer.asUint8List()),
  );
  Uint8List? best;
  var bestPages = 1 << 30;
  for (final d in _densities) {
    final (bytes, pages) = await _build(template, contribution, investor, schedule, sample, d, fonts);
    if (pages < bestPages) {
      best = bytes;
      bestPages = pages;
    }
    if (pages == 1) break;
  }
  return best!;
}

Future<(Uint8List, int)> _build(
  AgreementTemplate template,
  Contribution contribution,
  Investor? investor,
  List<ScheduleItem> schedule,
  bool sample,
  _Density d,
  (pw.Font, pw.Font, pw.MemoryImage) fonts,
) async {
  final (regular, bold, logo) = fonts;
  var pageCount = 0;

  final values = agreementValues(contribution, investor, schedule);
  String f(String? s) => fillAgreement(s ?? '', values);
  final ref = contribution.id.length >= 8 ? contribution.id.substring(0, 8).toUpperCase() : contribution.id;

  pw.TextStyle st(double size, {bool b = false, PdfColor color = _ink, double? height}) => pw.TextStyle(
      fontSize: size, fontWeight: b ? pw.FontWeight.bold : pw.FontWeight.normal, color: color, lineSpacing: height);

  pw.Widget signature(String party, String name, {String? capacity}) => pw.Expanded(
        child: pw.Container(
          padding: pw.EdgeInsets.all(d.gap * 0.6),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(6)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(party, style: st(11, b: true, color: _navy)),
            pw.SizedBox(height: d.gap * 0.4),
            pw.Text('الاسم: $name', style: st(9.5)),
            if (capacity != null) ...[
              pw.SizedBox(height: 3),
              pw.Text(capacity, style: st(8.5, color: _muted)),
            ],
            pw.SizedBox(height: d.gap),
            pw.Text('التوقيع: ............................', style: st(9.5)),
            pw.SizedBox(height: d.gap * 0.75),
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
        margin: pw.EdgeInsets.fromLTRB(d.margin, d.margin * 0.85, d.margin, d.margin * 0.85),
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
      footer: (ctx) {
        if (ctx.pageNumber > pageCount) pageCount = ctx.pageNumber;
        return pw.Container(
        padding: const pw.EdgeInsets.only(top: 8),
        decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _line))),
        child: pw.Row(children: [
          pw.Text('$companyName · مرجع $ref', style: st(7.5, color: _muted)),
          pw.Spacer(),
          pw.Text('صفحة ${ctx.pageNumber} من ${ctx.pagesCount}', style: st(7.5, color: _muted)),
        ]),
      );
      },
      build: (ctx) => [
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
          pw.Image(logo, width: d.logo),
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
        pw.SizedBox(height: d.gap),
        if ((template.intro ?? '').trim().isNotEmpty) ...[
          pw.Text(f(template.intro), style: st(d.intro, height: d.line), textAlign: pw.TextAlign.justify),
          pw.SizedBox(height: d.gap * 0.6),
        ],
        for (var i = 0; i < template.clauses.length; i++) ...[
          pw.Padding(
            padding: pw.EdgeInsets.only(top: d.clauseGap, bottom: d.clauseGap / 2),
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
          pw.Text(f(template.clauses[i].body), style: st(d.body, height: d.line), textAlign: pw.TextAlign.justify),
        ],
        if ((template.closing ?? '').trim().isNotEmpty) ...[
          pw.SizedBox(height: d.gap * 0.7),
          pw.Text(f(template.closing), style: st(d.body, height: d.line)),
        ],
        if (schedule.isNotEmpty) ...[
          pw.SizedBox(height: d.gap),
          pw.Row(children: [
            pw.Container(width: 3, height: 13, color: _orange),
            pw.SizedBox(width: 6),
            pw.Text('جدول الدفعات', style: st(11.5, b: true, color: _navy)),
          ]),
          pw.SizedBox(height: d.gap * 0.45),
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
              padding: pw.EdgeInsets.symmetric(horizontal: 6, vertical: d.row),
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
        pw.SizedBox(height: d.gap * 1.2),
        pw.Row(children: [
          signature('الطرف الأول', companySignatory, capacity: 'ممثلاً عن $companyName'),
          pw.SizedBox(width: 14),
          signature('الطرف الثاني', values['اسم_المساهم']!),
        ]),
      ],
    ),
  );
  final bytes = await doc.save();
  return (bytes, pageCount);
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
