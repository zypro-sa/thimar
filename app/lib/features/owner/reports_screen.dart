import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import 'reports_pdf.dart';

const _monthNames = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];

enum _Period { month, quarter, year, all }

/// التقارير: ملخص عام، جدول الاستحقاقات، المساهمون، والدفعات حسب الفترة
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  _Period _period = _Period.year;
  bool _exporting = false;

  DateTime? _periodFrom() {
    final now = DateTime.now();
    return switch (_period) {
      _Period.month => DateTime(now.year, now.month, 1),
      _Period.quarter => DateTime(now.year, now.month - 2, 1),
      _Period.year => DateTime(now.year, 1, 1),
      _Period.all => null,
    };
  }

  Future<void> _exportPdf() async {
    setState(() => _exporting = true);
    try {
      final repo = ref.read(repoProvider);
      final results = await Future.wait<Object?>([
        repo.contributions(),
        repo.investors(),
        repo.payments(),
        repo.profile(),
      ]);
      final profile = results[3] as Profile?;
      final bytes = await buildReportPdf(
        contributions: results[0] as List<Contribution>,
        investors: results[1] as List<Investor>,
        payments: results[2] as List<Payment>,
        periodLabel: _periodLabels[_period]!,
        periodFrom: _periodFrom(),
        preparedBy: profile?.fullName,
      );
      await Printing.sharePdf(bytes: bytes, filename: 'thimar-report-${isoDate(DateTime.now())}.pdf');
    } catch (_) {
      if (mounted) showMessage(context, 'تعذّر إنشاء ملف PDF', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  static const _periodLabels = {
    _Period.month: 'هذا الشهر',
    _Period.quarter: 'آخر 3 أشهر',
    _Period.year: 'هذه السنة',
    _Period.all: 'الكل',
  };

  @override
  Widget build(BuildContext context) {
    final contributions = ref.watch(contributionsProvider);
    final investors = ref.watch(investorsProvider).valueOrNull ?? const <Investor>[];
    final payments = ref.watch(allPaymentsProvider).valueOrNull ?? const <Payment>[];

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async => refreshAll(ref),
        child: asyncView(contributions, (all) {
          final live = all.where((c) => c.status != 'cancelled').toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
            children: [
              Row(children: [
                const Expanded(child: Text('التقارير', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700))),
                OutlinedButton.icon(
                  onPressed: _exporting ? null : _exportPdf,
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
                  icon: _exporting
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.picture_as_pdf_outlined, size: 20),
                  label: const Text('تصدير PDF'),
                ),
              ]),
              const SizedBox(height: 14),
              _SummaryCard(live, investorCount: investors.length),
              const SizedBox(height: 22),
              const SectionHeader('جدول الاستحقاقات'),
              const SizedBox(height: 2),
              Text('المبالغ المتبقية حسب شهر الاستحقاق، لتجهيز السيولة',
                  style: TextStyle(fontSize: 12, color: context.palette.muted)),
              const SizedBox(height: 8),
              _MaturitySchedule(live),
              const SizedBox(height: 22),
              const SectionHeader('الدفعات حسب الفترة'),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final p in _Period.values) _chip(_periodLabels[p]!, _period == p, () => setState(() => _period = p)),
              ]),
              const SizedBox(height: 10),
              _PaymentsByKind(payments, _period),
              const SizedBox(height: 22),
              const SectionHeader('حسب المساهم'),
              const SizedBox(height: 6),
              _ByInvestor(live, investors),
            ],
          );
        }, onRetry: () => refreshAll(ref)),
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    final p = context.palette;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onTap(),
      selectedColor: p.hero,
      backgroundColor: p.surface,
      side: BorderSide(color: selected ? p.hero : p.border),
      labelStyle: TextStyle(fontWeight: FontWeight.w600, color: selected ? Colors.white : p.neutralFg),
      shape: const StadiumBorder(),
    );
  }
}

// ---------- الملخص العام ----------
class _SummaryCard extends StatelessWidget {
  const _SummaryCard(this.live, {required this.investorCount});
  final List<Contribution> live;
  final int investorCount;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Totals(live);
    final open = live.where((c) => c.state() != DueState.completed).length;
    final done = live.length - open;
    final returns = live.fold<double>(0, (s, c) => s + c.returnAmount);
    final weightedRate = t.amount <= 0 ? 0.0 : live.fold<double>(0, (s, c) => s + c.returnRate * c.amount) / t.amount;
    final overdue = live.where((c) => c.state() == DueState.overdue).toList();
    final overdueAmount = overdue.fold<double>(0, (s, c) => s + c.remaining);

    return Column(children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: p.hero, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('ملخص كل المساهمات', style: TextStyle(fontSize: 13, color: p.heroMuted)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Figure('رأس المال', money(t.amount), labelColor: p.heroMuted, valueColor: Colors.white, size: 16)),
            Expanded(child: Figure('العوائد المستحقة', money(returns), labelColor: p.heroMuted, valueColor: Colors.white, size: 16)),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Figure('المدفوع', money(t.paid), labelColor: p.heroMuted, valueColor: Colors.white, size: 16)),
            Expanded(
                child: Figure('المتبقي', money(t.remaining),
                    labelColor: p.heroMuted, valueColor: const Color(0xFFFFB27A), size: 16)),
          ]),
          const SizedBox(height: 14),
          ProgressBar(t.progress, track: Colors.white.withValues(alpha: 0.18)),
          const SizedBox(height: 6),
          Text('تم سداد ${(t.progress * 100).round()}% من إجمالي المستحق',
              style: TextStyle(fontSize: 11, color: p.heroMuted)),
        ]),
      ),
      const SizedBox(height: 10),
      Panel(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(children: [
          InfoRow('عدد المساهمين', '$investorCount'),
          InfoRow('مساهمات قائمة', '$open'),
          InfoRow('مساهمات مكتملة', '$done'),
          InfoRow('متوسط نسبة العائد', '${weightedRate.toStringAsFixed(1)}%'),
          InfoRow(
            'متأخرات (${overdue.length})',
            '${money(overdueAmount)} ر.س',
            valueColor: overdue.isEmpty ? null : p.dangerFg,
            last: true,
          ),
        ]),
      ),
    ]);
  }
}

// ---------- جدول الاستحقاقات ----------
class _MaturitySchedule extends StatelessWidget {
  const _MaturitySchedule(this.live);
  final List<Contribution> live;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final now = DateTime.now();
    final open = live.where((c) => c.state() != DueState.completed).toList();

    final overdue = open.where((c) => c.state() == DueState.overdue).toList();
    final buckets = <_Bucket>[
      if (overdue.isNotEmpty) _Bucket('متأخرة', overdue, danger: true),
      for (var i = 0; i < 12; i++)
        () {
          final m = DateTime(now.year, now.month + i);
          final items = open
              .where((c) =>
                  c.state() != DueState.overdue && c.maturityDate.year == m.year && c.maturityDate.month == m.month)
              .toList();
          return _Bucket('${_monthNames[m.month - 1]} ${m.year}', items);
        }(),
    ];
    final later = open.where((c) => c.maturityDate.isAfter(DateTime(now.year, now.month + 12, 0))).toList();
    if (later.isNotEmpty) buckets.add(_Bucket('بعد ذلك', later));

    final shown = buckets.where((b) => b.items.isNotEmpty).toList();
    if (shown.isEmpty) {
      return Panel(child: Text('لا توجد استحقاقات قائمة', style: TextStyle(color: p.muted)));
    }
    final max = shown.map((b) => b.total).fold<double>(0, (a, b) => b > a ? b : a);

    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(children: [
        for (final b in shown)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(b.label,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: b.danger ? p.dangerFg : null)),
                ),
                Text('${b.items.length} · ', style: TextStyle(fontSize: 12, color: p.muted)),
                Text('${money(b.total)} ر.س', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              ]),
              const SizedBox(height: 6),
              LayoutBuilder(builder: (context, c) {
                final w = max <= 0 ? 0.0 : c.maxWidth * (b.total / max);
                return Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Container(
                    width: w < 4 ? 4 : w,
                    height: 8,
                    decoration: BoxDecoration(
                      color: b.danger ? p.dangerFg : p.accent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                );
              }),
            ]),
          ),
      ]),
    );
  }
}

class _Bucket {
  _Bucket(this.label, this.items, {this.danger = false})
      : total = items.fold<double>(0, (s, c) => s + c.remaining);
  final String label;
  final List<Contribution> items;
  final bool danger;
  final double total;
}

// ---------- الدفعات حسب الفترة ----------
class _PaymentsByKind extends StatelessWidget {
  const _PaymentsByKind(this.payments, this.period);
  final List<Payment> payments;
  final _Period period;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final now = DateTime.now();
    final DateTime? from = switch (period) {
      _Period.month => DateTime(now.year, now.month, 1),
      _Period.quarter => DateTime(now.year, now.month - 2, 1),
      _Period.year => DateTime(now.year, 1, 1),
      _Period.all => null,
    };
    final list = from == null ? payments : payments.where((x) => !x.paidOn.isBefore(from)).toList();
    final total = list.fold<double>(0, (s, x) => s + x.amount);

    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Column(children: [
        for (final e in Payment.kinds.entries)
          () {
            final items = list.where((x) => x.kind == e.key).toList();
            final sum = items.fold<double>(0, (s, x) => s + x.amount);
            return InfoRow('${e.value} (${items.length})', '${money(sum)} ر.س',
                valueColor: e.key == 'reversal' && sum != 0 ? p.dangerFg : null);
          }(),
        InfoRow('المجموع (${list.length} دفعة)', '${money(total)} ر.س', valueColor: p.success, last: true),
      ]),
    );
  }
}

// ---------- حسب المساهم ----------
class _ByInvestor extends StatelessWidget {
  const _ByInvestor(this.live, this.investors);
  final List<Contribution> live;
  final List<Investor> investors;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final rows = investors
        .map((i) => (i, Totals(live.where((c) => c.investorId == i.id).toList())))
        .where((r) => r.$2.totalDue > 0)
        .toList()
      ..sort((a, b) => b.$2.remaining.compareTo(a.$2.remaining));

    if (rows.isEmpty) {
      return Panel(child: Text('لا توجد بيانات بعد', style: TextStyle(color: p.muted)));
    }

    TextStyle head = TextStyle(fontSize: 11, color: p.muted, fontWeight: FontWeight.w600);
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      child: Column(children: [
        Row(children: [
          Expanded(flex: 4, child: Text('المساهم', style: head)),
          Expanded(flex: 3, child: Text('المساهمة', style: head)),
          Expanded(flex: 3, child: Text('حصل', style: head)),
          Expanded(flex: 3, child: Text('متبقي', style: head)),
        ]),
        const SizedBox(height: 6),
        for (var i = 0; i < rows.length; i++)
          InkWell(
            onTap: () => context.push('/investors/${rows[i].$1.id}'),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: p.divider))),
              child: Row(children: [
                Expanded(
                  flex: 4,
                  child: Text(rows[i].$1.fullName,
                      overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                ),
                Expanded(flex: 3, child: Text(money(rows[i].$2.amount), style: const TextStyle(fontSize: 12))),
                Expanded(
                    flex: 3, child: Text(money(rows[i].$2.paid), style: TextStyle(fontSize: 12, color: p.success))),
                Expanded(
                  flex: 3,
                  child: Text(money(rows[i].$2.remaining),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.accentText)),
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}
