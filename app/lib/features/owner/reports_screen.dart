import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';

import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import 'owner_home_screen.dart';
import 'reports_pdf.dart';
import '../contribution/proof.dart';

const _monthNames = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];

enum _Period { all, month, quarter, year, custom }

/// التقارير: عام لكل المساهمين أو خاص بمساهم، لكل الفترات أو لفترة محددة.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  _Period _period = _Period.all;
  DateTimeRange? _range;
  String? _investorId;
  bool _exporting = false;

  static const _periodLabels = {
    _Period.all: 'كل الفترات',
    _Period.month: 'هذا الشهر',
    _Period.quarter: 'آخر 3 أشهر',
    _Period.year: 'هذه السنة',
    _Period.custom: 'فترة محددة',
  };

  /// بداية ونهاية الفترة (null = بلا حد)
  (DateTime?, DateTime?) _bounds() {
    final now = DateTime.now();
    return switch (_period) {
      _Period.all => (null, null),
      _Period.month => (DateTime(now.year, now.month, 1), null),
      _Period.quarter => (DateTime(now.year, now.month - 2, 1), null),
      _Period.year => (DateTime(now.year, 1, 1), null),
      _Period.custom => (_range?.start, _range?.end),
    };
  }

  String _periodText() {
    if (_period == _Period.custom && _range != null) {
      return 'من ${date(_range!.start)} إلى ${date(_range!.end)}';
    }
    return _periodLabels[_period]!;
  }

  bool _inRange(DateTime d) {
    final (from, to) = _bounds();
    if (from != null && d.isBefore(from)) return false;
    if (to != null && d.isAfter(to)) return false;
    return true;
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2015),
      lastDate: DateTime(now.year + 10),
      initialDateRange: _range ?? DateTimeRange(start: DateTime(now.year, now.month, 1), end: now),
      helpText: 'اختر الفترة',
      saveText: 'تم',
    );
    if (r != null) {
      setState(() {
        _range = r;
        _period = _Period.custom;
      });
    }
  }

  /// يطبّق المرشحات على البيانات
  _Filtered _filter(List<Contribution> all, List<Investor> investors, List<Payment> payments) {
    final investor = _investorId == null ? null : investors.where((i) => i.id == _investorId).firstOrNull;
    final scoped = investor == null ? all : all.where((c) => c.investorId == investor.id).toList();
    final ids = scoped.map((c) => c.id).toSet();
    final live = scoped.where((c) => c.status != 'cancelled').toList();
    final pays = payments.where((x) => ids.contains(x.contributionId) && _inRange(x.paidOn)).toList();
    final (from, to) = _bounds();
    final started =
        (from == null && to == null) ? <Contribution>[] : live.where((c) => _inRange(c.startDate)).toList();
    return _Filtered(
      investor: investor,
      investors: investor == null ? investors : [investor],
      live: live,
      payments: pays,
      started: started,
    );
  }

  /// أقساط المساهمات القائمة ضمن نطاق التقرير
  List<ScheduleItem> _scheduleFor(List<Contribution> live, List<ScheduleItem> all) {
    final ids = live.where((c) => c.status == 'active' && c.remaining > 0).map((c) => c.id).toSet();
    return all.where((x) => ids.contains(x.contributionId)).toList();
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
        repo.allSchedule(),
      ]);
      final f = _filter(
        results[0] as List<Contribution>,
        results[1] as List<Investor>,
        results[2] as List<Payment>,
      );
      final bytes = await buildReportPdf(
        contributions: f.live,
        investors: f.investors,
        payments: f.payments,
        started: f.started,
        periodLabel: _periodText(),
        investor: f.investor,
        preparedBy: (results[3] as Profile?)?.fullName,
        schedule: _scheduleFor(f.live, results[4] as List<ScheduleItem>),
      );
      final who = f.investor == null ? 'report' : 'statement';
      await Printing.sharePdf(bytes: bytes, filename: 'thimar-$who-${isoDate(DateTime.now())}.pdf');
    } catch (_) {
      if (mounted) showMessage(context, 'تعذّر إنشاء ملف PDF', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final contributions = ref.watch(contributionsProvider);
    final investors = ref.watch(investorsProvider).valueOrNull ?? const <Investor>[];
    final payments = ref.watch(allPaymentsProvider).valueOrNull ?? const <Payment>[];
    final openSchedule = ref.watch(openScheduleProvider).valueOrNull ?? const <ScheduleItem>[];

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async => refreshAll(ref),
        child: asyncView(contributions, (all) {
          final f = _filter(all, investors, payments);
          final scoped = f.investor != null;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
            children: [
              Row(children: [
                const Expanded(child: Text('التقارير', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700))),
                if (ref.watch(canProvider(Perm.reportsExport)))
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

              // المرشحات
              Panel(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('إعداد التقرير', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.primary)),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String?>(
                    key: ValueKey('rep-inv-${investors.length}-$_investorId'),
                    initialValue: investors.any((i) => i.id == _investorId) ? _investorId : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'المساهم'),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('كل المساهمين')),
                      for (final i in investors) DropdownMenuItem<String?>(value: i.id, child: Text(i.fullName)),
                    ],
                    onChanged: (v) => setState(() => _investorId = v),
                  ),
                  const SizedBox(height: 12),
                  Text('الفترة', style: TextStyle(fontSize: 13, color: p.neutralFg)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final x in _Period.values)
                      _chip(
                        x == _Period.custom && _range != null ? _periodText() : _periodLabels[x]!,
                        _period == x,
                        () => x == _Period.custom ? _pickRange() : setState(() => _period = x),
                      ),
                  ]),
                  if (_period == _Period.custom && _range == null) ...[
                    const SizedBox(height: 8),
                    Text('اختر تاريخ البداية والنهاية', style: TextStyle(fontSize: 12, color: p.warnFg)),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    _period == _Period.all
                        ? 'الفترة تطبّق على الدفعات والمساهمات الجديدة. الأرصدة تظهر كما هي اليوم.'
                        : 'الدفعات والمساهمات الجديدة خلال: ${_periodText()}. الأرصدة تظهر كما هي اليوم.',
                    style: TextStyle(fontSize: 11.5, color: p.muted),
                  ),
                ]),
              ),
              const SizedBox(height: 14),

              if (scoped) ...[
                Panel(
                  onTap: () => context.push('/investors/${f.investor!.id}'),
                  child: Row(children: [
                    Avatar(f.investor!.fullName, size: 44, filled: true),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('كشف حساب', style: TextStyle(fontSize: 12, color: p.muted)),
                        Text(f.investor!.fullName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      ]),
                    ),
                    Icon(Icons.chevron_left, color: p.muted),
                  ]),
                ),
                const SizedBox(height: 10),
              ],
              _SummaryCard(f.live, investorCount: f.investors.length, started: f.started, showInvestors: !scoped),
              const SizedBox(height: 22),
              const SectionHeader('الدفعات القادمة حسب الشهر'),
              const SizedBox(height: 2),
              Text('ما يجب دفعه للمساهمين في كل شهر حسب جداول الدفعات', style: TextStyle(fontSize: 12, color: p.muted)),
              const SizedBox(height: 8),
              _MaturitySchedule(_scheduleFor(f.live, openSchedule)),
              const SizedBox(height: 22),
              SectionHeader('الدفعات · ${_periodText()}'),
              const SizedBox(height: 6),
              _PaymentsByKind(f.payments),
              const SizedBox(height: 22),
              if (!scoped) ...[
                const SectionHeader('حسب المساهم'),
                const SizedBox(height: 6),
                _ByInvestor(f.live, f.investors),
              ] else ...[
                SectionHeader('المساهمات (${f.live.length})'),
                const SizedBox(height: 6),
                if (f.live.isEmpty)
                  Panel(child: Text('لا توجد مساهمات', style: TextStyle(color: p.muted)))
                else
                  for (final c in f.live) ...[
                    ContributionTile(c, showName: false),
                    const SizedBox(height: 10),
                  ],
                const SizedBox(height: 12),
                SectionHeader('سجل الدفعات (${f.payments.length})'),
                const SizedBox(height: 6),
                if (f.payments.isEmpty)
                  Panel(child: Text('لا توجد دفعات في هذه الفترة', style: TextStyle(color: p.muted)))
                else
                  Panel(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                    child: Column(children: [
                      for (var i = 0; i < f.payments.length; i++)
                        PaymentRow(f.payments[i],
                            last: i == f.payments.length - 1,
                            onTap: () => showPaymentDetails(context, f.payments[i])),
                    ]),
                  ),
              ],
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

class _Filtered {
  _Filtered({
    required this.investor,
    required this.investors,
    required this.live,
    required this.payments,
    required this.started,
  });
  final Investor? investor;
  final List<Investor> investors;
  final List<Contribution> live;
  final List<Payment> payments;
  final List<Contribution> started;
}

// ---------- الملخص العام ----------
class _SummaryCard extends StatelessWidget {
  const _SummaryCard(this.live, {required this.investorCount, required this.started, this.showInvestors = true});
  final List<Contribution> live;
  final int investorCount;
  final List<Contribution> started;
  final bool showInvestors;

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
          if (showInvestors) InfoRow('عدد المساهمين', '$investorCount'),
          if (started.isNotEmpty)
            InfoRow('مساهمات جديدة في الفترة (${started.length})',
                '${money(started.fold<double>(0, (s, c) => s + c.amount))} ر.س'),
          InfoRow('مساهمات قائمة', '$open'),
          InfoRow('مساهمات مكتملة', '$done'),
          InfoRow('متوسط العائد السنوي', '${weightedRate.toStringAsFixed(1)}%'),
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
  const _MaturitySchedule(this.items);

  /// الأقساط غير المسددة للمساهمات المعروضة
  final List<ScheduleItem> items;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final now = DateTime.now();
    final overdue = items.where((x) => x.status == 'overdue').toList();
    final rest = items.where((x) => x.status != 'overdue').toList();
    final buckets = <_Bucket>[
      if (overdue.isNotEmpty) _Bucket('متأخرة', overdue, danger: true),
      for (var i = 0; i < 12; i++)
        () {
          final m = DateTime(now.year, now.month + i);
          return _Bucket('${_monthNames[m.month - 1]} ${m.year}',
              rest.where((x) => x.dueDate.year == m.year && x.dueDate.month == m.month).toList());
        }(),
    ];
    final later = rest.where((x) => x.dueDate.isAfter(DateTime(now.year, now.month + 12, 0))).toList();
    if (later.isNotEmpty) buckets.add(_Bucket('بعد ذلك', later));

    final shown = buckets.where((b) => b.count > 0).toList();
    if (shown.isEmpty) {
      return Panel(child: Text('لا توجد دفعات قادمة', style: TextStyle(color: p.muted)));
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
                Text('${b.count} · ', style: TextStyle(fontSize: 12, color: p.muted)),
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
  _Bucket(this.label, List<ScheduleItem> items, {this.danger = false})
      : count = items.length,
        total = items.fold<double>(0, (s, x) => s + x.remaining);
  final String label;
  final int count;
  final bool danger;
  final double total;
}

// ---------- الدفعات حسب النوع ----------
class _PaymentsByKind extends StatelessWidget {
  const _PaymentsByKind(this.list);
  final List<Payment> list;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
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
