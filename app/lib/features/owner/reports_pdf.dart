import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/format.dart';
import '../../data/models.dart';

// ألوان الهوية
const _navy = PdfColor.fromInt(0xFF0B3A6E);
const _navySoft = PdfColor.fromInt(0xFFE8EEF7);
const _orange = PdfColor.fromInt(0xFFF07A1A);
const _orangeSoft = PdfColor.fromInt(0xFFFFF3E8);
const _orangeText = PdfColor.fromInt(0xFF9A4A0B);
const _ink = PdfColor.fromInt(0xFF0F1B2D);
const _muted = PdfColor.fromInt(0xFF5B6778);
const _line = PdfColor.fromInt(0xFFE3E8F0);
const _zebra = PdfColor.fromInt(0xFFF7F9FC);
const _green = PdfColor.fromInt(0xFF0B7A55);
const _red = PdfColor.fromInt(0xFF9B1C1C);

const _monthNames = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];

/// يبني تقرير المساهمات بصيغة PDF (A4، عربي من اليمين لليسار).
/// القوائم تصل مُرشّحة مسبقاً (حسب المساهم والفترة).
/// إذا حُدّد [investor] يصبح التقرير كشف حساب لذلك المساهم.
Future<Uint8List> buildReportPdf({
  required List<Contribution> contributions,
  required List<Investor> investors,
  required List<Payment> payments,
  required String periodLabel,
  List<Contribution> started = const [],
  Investor? investor,
  String? preparedBy,
  List<ScheduleItem> schedule = const [],
}) async {
  final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/IBMPlexSansArabic-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/IBMPlexSansArabic-Bold.ttf'));
  final logo = pw.MemoryImage((await rootBundle.load('assets/brand/afnaar_mark.png')).buffer.asUint8List());

  final now = DateTime.now();
  final live = contributions.where((c) => c.status != 'cancelled').toList();
  final t = Totals(live);
  final open = live.where((c) => c.state() != DueState.completed).toList();
  final returns = live.fold<double>(0, (s, c) => s + c.returnAmount);
  final weightedRate = t.amount <= 0 ? 0.0 : live.fold<double>(0, (s, c) => s + c.returnRate * c.amount) / t.amount;

  final doc = pw.Document(
    title: 'تقرير المساهمات - ثمار',
    author: 'مؤسسة أفنار',
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
  );

  pw.TextStyle st(double size, {bool b = false, PdfColor color = _ink}) =>
      pw.TextStyle(fontSize: size, fontWeight: b ? pw.FontWeight.bold : pw.FontWeight.normal, color: color);

  // ---------- عناصر مشتركة ----------
  pw.Widget sectionTitle(String title, [String? sub]) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 18, bottom: 8),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Container(width: 4, height: 16, color: _orange),
          pw.SizedBox(width: 8),
          pw.Text(title, style: st(13, b: true, color: _navy)),
          if (sub != null) ...[
            pw.SizedBox(width: 8),
            pw.Text(sub, style: st(8.5, color: _muted)),
          ],
        ]),
      );

  pw.Widget kpi(String label, String value, {PdfColor color = _ink, PdfColor bg = PdfColors.white}) => pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.fromLTRB(10, 9, 10, 9),
          decoration: pw.BoxDecoration(
            color: bg,
            border: pw.Border.all(color: _line, width: 0.8),
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(label, style: st(8, color: _muted)),
            pw.SizedBox(height: 3),
            pw.Text(value, style: st(13, b: true, color: color)),
            pw.Text('ر.س', style: st(7, color: _muted)),
          ]),
        ),
      );

  /// جدول بترويسة كحلية وصفوف متناوبة. [flex] نسب الأعمدة، [align] محاذاة كل عمود.
  pw.Widget table({
    required List<String> headers,
    required List<List<String>> rows,
    required List<int> flex,
    List<PdfColor?>? colors,
    List<String>? footer,
  }) {
    pw.Widget cell(String text, int i, {bool header = false, bool foot = false, PdfColor? color}) => pw.Expanded(
          flex: flex[i],
          child: pw.Padding(
            padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: pw.Text(
              text,
              textAlign: i == 0 ? pw.TextAlign.right : pw.TextAlign.left,
              style: header
                  ? st(8.5, b: true, color: PdfColors.white)
                  : st(9, b: foot || (color != null), color: color ?? _ink),
            ),
          ),
        );

    return pw.Column(children: [
      pw.Container(
        decoration: const pw.BoxDecoration(
          color: _navy,
          borderRadius: pw.BorderRadius.only(topLeft: pw.Radius.circular(5), topRight: pw.Radius.circular(5)),
        ),
        child: pw.Row(children: [for (var i = 0; i < headers.length; i++) cell(headers[i], i, header: true)]),
      ),
      for (var r = 0; r < rows.length; r++)
        pw.Container(
          decoration: pw.BoxDecoration(
            color: r.isOdd ? _zebra : PdfColors.white,
            border: const pw.Border(bottom: pw.BorderSide(color: _line, width: 0.6)),
          ),
          child: pw.Row(children: [
            for (var i = 0; i < rows[r].length; i++) cell(rows[r][i], i, color: colors == null ? null : colors[i]),
          ]),
        ),
      if (footer != null)
        pw.Container(
          color: _navySoft,
          child: pw.Row(children: [for (var i = 0; i < footer.length; i++) cell(footer[i], i, foot: true)]),
        ),
    ]);
  }

  // ---------- الدفعات القادمة حسب الشهر (من جداول الدفعات) ----------
  final inst = schedule.isNotEmpty
      ? (List.of(schedule)..sort((a, b) => a.dueDate.compareTo(b.dueDate)))
      : [
          for (final c in open)
            ScheduleItem(
              seq: 1,
              dueDate: c.maturityDate,
              amount: c.remaining,
              status: c.state() == DueState.overdue ? 'overdue' : 'upcoming',
            ),
        ];
  final buckets = <(String, List<ScheduleItem>, bool)>[];
  final instOverdue = inst.where((x) => x.status == 'overdue').toList();
  final instRest = inst.where((x) => x.status != 'overdue').toList();
  if (instOverdue.isNotEmpty) buckets.add(('متأخرة', instOverdue, true));
  for (var i = 0; i < 12; i++) {
    final m = DateTime(now.year, now.month + i);
    final items = instRest.where((x) => x.dueDate.year == m.year && x.dueDate.month == m.month).toList();
    if (items.isNotEmpty) buckets.add(('${_monthNames[m.month - 1]} ${m.year}', items, false));
  }
  final later = instRest.where((x) => x.dueDate.isAfter(DateTime(now.year, now.month + 12, 0))).toList();
  if (later.isNotEmpty) buckets.add(('بعد ذلك', later, false));
  double sumRemaining(List<ScheduleItem> l) => l.fold<double>(0, (s, x) => s + x.remaining);
  final maxBucket = buckets.isEmpty ? 0.0 : buckets.map((b) => sumRemaining(b.$2)).reduce((a, b) => a > b ? a : b);

  pw.Widget scheduleTable() {
    if (buckets.isEmpty) return pw.Text('لا توجد دفعات قادمة', style: st(9, color: _muted));
    return pw.Column(children: [
      pw.Container(
        decoration: const pw.BoxDecoration(
          color: _navy,
          borderRadius: pw.BorderRadius.only(topLeft: pw.Radius.circular(5), topRight: pw.Radius.circular(5)),
        ),
        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: pw.Row(children: [
          pw.Expanded(flex: 3, child: pw.Text('الشهر', style: st(8.5, b: true, color: PdfColors.white))),
          pw.Expanded(flex: 2, child: pw.Text('عدد الدفعات', style: st(8.5, b: true, color: PdfColors.white))),
          pw.Expanded(flex: 3, child: pw.Text('المبلغ المتبقي', style: st(8.5, b: true, color: PdfColors.white))),
          pw.Expanded(flex: 5, child: pw.SizedBox()),
        ]),
      ),
      for (var r = 0; r < buckets.length; r++)
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: pw.BoxDecoration(
            color: r.isOdd ? _zebra : PdfColors.white,
            border: const pw.Border(bottom: pw.BorderSide(color: _line, width: 0.6)),
          ),
          child: pw.Row(children: [
            pw.Expanded(
                flex: 3,
                child: pw.Text(buckets[r].$1, style: st(9, b: buckets[r].$3, color: buckets[r].$3 ? _red : _ink))),
            pw.Expanded(flex: 2, child: pw.Text('${buckets[r].$2.length}', style: st(9))),
            pw.Expanded(flex: 3, child: pw.Text(money(sumRemaining(buckets[r].$2)), style: st(9, b: true))),
            pw.Expanded(
              flex: 5,
              child: pw.LayoutBuilder(builder: (ctx, c) {
                final w = (c?.maxWidth ?? 100) * (maxBucket <= 0 ? 0 : sumRemaining(buckets[r].$2) / maxBucket);
                return pw.Align(
                  alignment: pw.Alignment.centerRight,
                  child: pw.Container(
                    width: w < 3 ? 3 : w,
                    height: 6,
                    decoration: pw.BoxDecoration(
                      color: buckets[r].$3 ? _red : _orange,
                      borderRadius: pw.BorderRadius.circular(3),
                    ),
                  ),
                );
              }),
            ),
          ]),
        ),
    ]);
  }

  // ---------- الدفعات ----------
  final periodPayments = List.of(payments)..sort((a, b) => a.paidOn.compareTo(b.paidOn));
  final title = investor == null ? 'تقرير المساهمات' : 'كشف حساب مساهم';
  final paymentRows = Payment.kinds.entries.map((e) {
    final items = periodPayments.where((x) => x.kind == e.key).toList();
    return [e.value, '${items.length}', money(items.fold<double>(0, (s, x) => s + x.amount))];
  }).toList();
  final paymentsTotal = periodPayments.fold<double>(0, (s, x) => s + x.amount);

  // ---------- حسب المساهم ----------
  final investorRows = investors
      .map((i) {
        final mine = live.where((c) => c.investorId == i.id).toList();
        final mineOpen = mine.where((c) => c.state() != DueState.completed).toList()
          ..sort((a, b) => a.maturityDate.compareTo(b.maturityDate));
        return (i, Totals(mine), mineOpen.isEmpty ? null : mineOpen.first.maturityDate);
      })
      .where((r) => r.$2.totalDue > 0)
      .toList()
    ..sort((a, b) => b.$2.remaining.compareTo(a.$2.remaining));

  // ---------- الصفحات ----------
  doc.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.fromLTRB(32, 28, 32, 28),
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        buildBackground: (ctx) => pw.FullPage(
          ignoreMargins: true,
          child: pw.Column(children: [
            pw.Container(height: 5, color: _navy),
            pw.Container(height: 2, color: _orange),
            pw.Spacer(),
          ]),
        ),
      ),
      header: (ctx) => ctx.pageNumber == 1
          ? pw.SizedBox()
          : pw.Container(
              padding: const pw.EdgeInsets.only(bottom: 8),
              margin: const pw.EdgeInsets.only(bottom: 6),
              decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _line))),
              child: pw.Row(children: [
                pw.Text(investor == null ? '$title · ثمار' : '$title · ${investor.fullName}',
                    style: st(9, b: true, color: _navy)),
                pw.Spacer(),
                pw.Text(date(now), style: st(8, color: _muted)),
              ]),
            ),
      footer: (ctx) => pw.Container(
        padding: const pw.EdgeInsets.only(top: 8),
        decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _line))),
        child: pw.Row(children: [
          pw.Text('سري · للاستخدام الداخلي لمؤسسة أفنار', style: st(7.5, color: _muted)),
          pw.Spacer(),
          pw.Text('صفحة ${ctx.pageNumber} من ${ctx.pagesCount}', style: st(7.5, color: _muted)),
        ]),
      ),
      build: (ctx) => [
        // الترويسة
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
          pw.Image(logo, width: 78),
          pw.SizedBox(width: 14),
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('مؤسسة أفنار للعقارات والمقاولات', style: st(9, color: _muted)),
              pw.SizedBox(height: 2),
              pw.Text(title, style: st(22, b: true, color: _navy)),
              pw.Text(investor == null ? 'ثمار · برنامج المساهمين' : investor.fullName,
                  style: st(investor == null ? 9.5 : 12, b: investor != null, color: _orangeText)),
            ]),
          ),
          pw.Container(
            padding: const pw.EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: pw.BoxDecoration(color: _navySoft, borderRadius: pw.BorderRadius.circular(6)),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('تاريخ التقرير', style: st(7.5, color: _muted)),
              pw.Text(date(now), style: st(10, b: true)),
              pw.SizedBox(height: 4),
              pw.Text('الفترة', style: st(7.5, color: _muted)),
              pw.Text(periodLabel, style: st(10, b: true)),
            ]),
          ),
        ]),
        pw.SizedBox(height: 16),

        // المؤشرات
        pw.Row(children: [
          kpi('رأس المال', money(t.amount)),
          pw.SizedBox(width: 8),
          kpi('العوائد المستحقة', money(returns)),
          pw.SizedBox(width: 8),
          kpi('المدفوع', money(t.paid), color: _green),
          pw.SizedBox(width: 8),
          kpi('المتبقي', money(t.remaining), color: _orangeText, bg: _orangeSoft),
        ]),
        pw.SizedBox(height: 10),
        pw.Row(children: [
          pw.Text('نسبة السداد ${(t.progress * 100).round()}%', style: st(8.5, b: true, color: _navy)),
          pw.SizedBox(width: 10),
          pw.Expanded(
            child: pw.Container(
              height: 7,
              decoration: pw.BoxDecoration(color: _line, borderRadius: pw.BorderRadius.circular(4)),
              child: pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pw.LayoutBuilder(builder: (ctx, c) {
                  final w = (c?.maxWidth ?? 0) * t.progress;
                  return pw.Container(
                    width: w,
                    height: 7,
                    decoration: pw.BoxDecoration(color: _orange, borderRadius: pw.BorderRadius.circular(4)),
                  );
                }),
              ),
            ),
          ),
        ]),

        if (investor != null) ...[
          sectionTitle('بيانات المساهم'),
          table(
            headers: ['البيان', 'القيمة'],
            flex: [2, 3],
            rows: [
              ['الاسم', investor.fullName],
              if (investor.phone != null) ['الجوال', investor.phone!],
              if (investor.email != null) ['البريد', investor.email!],
              if (investor.bankName != null) ['البنك', investor.bankName!],
              if (investor.iban != null) ['الآيبان', investor.iban!],
            ],
          ),
        ],

        // الملخص
        sectionTitle('الملخص'),
        table(
          headers: ['البند', 'القيمة'],
          flex: [3, 2],
          rows: [
            if (investor == null) ['عدد المساهمين', '${investors.length}'],
            if (started.isNotEmpty)
              [
                'مساهمات جديدة في الفترة (${started.length})',
                '${money(started.fold<double>(0, (s, c) => s + c.amount))} ر.س',
              ],
            ['المساهمات القائمة', '${open.length}'],
            ['المساهمات المكتملة', '${live.length - open.length}'],
            ['الإجمالي المستحق (رأس المال + العوائد)', '${money(t.totalDue)} ر.س'],
            ['متوسط العائد السنوي (مرجّح بالمبلغ)', '${weightedRate.toStringAsFixed(1)}%'],
            ['المتأخرات (${instOverdue.length} دفعة)', '${money(sumRemaining(instOverdue))} ر.س'],
          ],
        ),

        // الاستحقاقات
        sectionTitle('الدفعات القادمة حسب الشهر', 'حسب جداول الدفعات'),
        scheduleTable(),

        // الدفعات
        sectionTitle('الدفعات', periodLabel),
        table(
          headers: ['النوع', 'العدد', 'المبلغ (ر.س)'],
          flex: [4, 2, 3],
          rows: paymentRows,
          footer: ['المجموع', '${periodPayments.length}', money(paymentsTotal)],
        ),

        if (investor == null) ...[
        // المساهمون
          sectionTitle('تفصيل المساهمين', 'مرتب حسب المبلغ المتبقي'),
          if (investorRows.isEmpty)
            pw.Text('لا توجد بيانات', style: st(9, color: _muted))
          else
            table(
              headers: ['المساهم', 'المساهمة', 'المستحق', 'حصل', 'متبقي', 'أقرب استحقاق'],
              flex: [4, 3, 3, 3, 3, 3],
              colors: [null, null, null, _green, _orangeText, null],
              rows: [
                for (final r in investorRows)
                  [
                    r.$1.fullName,
                    money(r.$2.amount),
                    money(r.$2.totalDue),
                    money(r.$2.paid),
                    money(r.$2.remaining),
                    r.$3 == null ? '—' : date(r.$3!),
                  ],
              ],
              footer: [
                'الإجمالي',
                money(investorRows.fold<double>(0, (s, r) => s + r.$2.amount)),
                money(investorRows.fold<double>(0, (s, r) => s + r.$2.totalDue)),
                money(investorRows.fold<double>(0, (s, r) => s + r.$2.paid)),
                money(investorRows.fold<double>(0, (s, r) => s + r.$2.remaining)),
                '',
              ],
            ),
        ] else ...[
          sectionTitle('المساهمات', '${live.length}'),
          if (live.isEmpty)
            pw.Text('لا توجد مساهمات', style: st(9, color: _muted))
          else
            table(
              headers: ['التاريخ', 'المبلغ', 'العائد السنوي', 'المدة', 'الاستحقاق', 'المستحق', 'حصل', 'متبقي'],
              flex: [3, 3, 2, 2, 3, 3, 3, 3],
              colors: [null, null, null, null, null, null, _green, _orangeText],
              rows: [
                for (final c in (List.of(live)..sort((a, b) => a.startDate.compareTo(b.startDate))))
                  [
                    date(c.startDate),
                    money(c.amount),
                    '${money(c.returnRate)}%',
                    months(c.durationMonths),
                    date(c.maturityDate),
                    money(c.totalDue),
                    money(c.paid),
                    money(c.remaining),
                  ],
              ],
              footer: [
                'الإجمالي',
                money(t.amount),
                '',
                '',
                '',
                money(t.totalDue),
                money(t.paid),
                money(t.remaining),
              ],
            ),
          if (inst.isNotEmpty) ...[
            sectionTitle('الدفعات القادمة', '${inst.length}'),
            table(
              headers: ['التاريخ', 'المبلغ', 'المسدد منه', 'المتبقي', 'الحالة'],
              flex: [3, 3, 3, 3, 3],
              colors: [null, null, _green, _orangeText, null],
              rows: [
                for (final x in inst)
                  [date(x.dueDate), money(x.amount), money(x.paidAmount), money(x.remaining), x.statusLabel],
              ],
              footer: ['المجموع', money(inst.fold<double>(0, (s, x) => s + x.amount)), '', money(sumRemaining(inst)), ''],
            ),
          ],
          sectionTitle('سجل الدفعات', periodLabel),
          if (periodPayments.isEmpty)
            pw.Text('لا توجد دفعات في هذه الفترة', style: st(9, color: _muted))
          else
            table(
              headers: ['التاريخ', 'النوع', 'الطريقة', 'المرجع', 'المبلغ (ر.س)'],
              flex: [3, 3, 3, 4, 3],
              rows: [
                for (final x in periodPayments)
                  [date(x.paidOn), x.kindLabel, x.methodLabel, x.reference ?? '—', money(x.amount)],
              ],
              footer: ['المجموع', '', '', '', money(paymentsTotal)],
            ),
        ],

        pw.SizedBox(height: 18),
        pw.Text(
          'المبالغ بالريال السعودي. نسبة العائد سنوية، والعائد محسوب حسب مدة كل مساهمة. '
          'لا تشمل الإجماليات المساهمات الملغاة.${preparedBy == null ? '' : ' أعدّه: $preparedBy.'}',
          style: st(7.5, color: _muted),
        ),
      ],
    ),
  );

  return doc.save();
}
