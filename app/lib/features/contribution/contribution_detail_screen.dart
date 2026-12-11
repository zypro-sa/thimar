import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import '../owner/owner_home_screen.dart';
import 'payment_sheet.dart';
import 'proof.dart';
import 'schedule_widgets.dart';
import '../agreement/agreement_card.dart';

/// تفاصيل مساهمة: كل الحقول، وكم حصل وكم متبقي، وسجل الدفعات.
/// المالك يرى أيضاً زر تسجيل دفعة وخيارات الحالة.
class ContributionDetailScreen extends ConsumerWidget {
  const ContributionDetailScreen({super.key, required this.contributionId});
  final String contributionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final canEdit = ref.watch(canProvider(Perm.contributionsEdit));
    final canPay = ref.watch(canProvider(Perm.paymentsAdd));
    final canInvestors = ref.watch(canProvider(Perm.investorsView));
    final contribution = ref.watch(contributionProvider(contributionId));
    final payments = ref.watch(paymentsProvider(contributionId));
    final schedule = ref.watch(scheduleProvider(contributionId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('تفاصيل المساهمة'),
        actions: [
          if (canEdit && contribution.hasValue) _StatusMenu(contribution.value!),
        ],
      ),
      bottomNavigationBar: canPay && contribution.hasValue && contribution.value!.status == 'active'
          ? SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                decoration: BoxDecoration(color: p.surface, border: Border(top: BorderSide(color: p.border))),
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: p.accent, foregroundColor: p.onAccent),
                  onPressed: () => showPaymentSheet(context, contribution.value!),
                  child: const Text('تسجيل دفعة'),
                ),
              ),
            )
          : null,
      body: SafeArea(
        child: asyncView(contribution, (c) {
          return RefreshIndicator(
            onRefresh: () async => refreshAll(ref),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                Panel(
                  onTap: canInvestors ? () => context.push('/investors/${c.investorId}') : null,
                  child: Row(children: [
                    Avatar(c.investorName, size: 48, filled: true),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(c.investorName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    ),
                    StatusChip.forContribution(context, c),
                  ]),
                ),
                const SizedBox(height: 12),
                AgreementCard(c),
                const SizedBox(height: 12),
                _Summary(c),
                const SizedBox(height: 12),
                Panel(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: Column(children: [
                    InfoRow('رقم العقد', c.contractRef),
                    InfoRow('مبلغ المساهمة', '${money(c.amount)} ر.س'),
                    InfoRow('تاريخ المساهمة', date(c.startDate)),
                    InfoRow('نسبة العائد السنوية', '${money(c.returnRate)}%'),
                    InfoRow('مدة المساهمة', months(c.durationMonths)),
                    InfoRow('تاريخ الاستحقاق', date(c.maturityDate)),
                    InfoRow('قيمة العائد', '${money(c.returnAmount)} ر.س'),
                    InfoRow('الإجمالي المستحق', '${money(c.totalDue)} ر.س'),
                    InfoRow('طريقة السداد', c.scheduleLabel, last: c.notes == null),
                    if (c.notes != null) InfoRow('ملاحظات', c.notes!, last: true),
                  ]),
                ),
                const SizedBox(height: 18),
                Row(children: [
                  const Expanded(child: SectionHeader('جدول الدفعات')),
                  if (canEdit && (payments.valueOrNull?.isEmpty ?? false))
                    TextButton.icon(
                      onPressed: () => showScheduleSettings(context, c),
                      icon: const Icon(Icons.tune, size: 18),
                      label: const Text('تغيير'),
                    ),
                ]),
                if (c.remaining > 0 && c.status == 'active') ...[
                  Panel(
                    color: c.overdueCount > 0 ? p.dangerBg : p.avatarBg,
                    borderColor: c.overdueCount > 0 ? p.dangerBg : p.avatarBg,
                    child: Row(children: [
                      Icon(c.overdueCount > 0 ? Icons.warning_amber_rounded : Icons.event_available_outlined,
                          color: c.overdueCount > 0 ? p.dangerFg : p.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          c.overdueCount > 0
                              ? '${c.overdueCount == 1 ? 'قسط متأخر' : '${c.overdueCount} أقساط متأخرة'} · المستحق الآن ${money(c.dueAmount)} ر.س'
                              : 'الدفعة القادمة: ${money(c.dueAmount)} ر.س في ${date(c.dueDate)}',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, color: c.overdueCount > 0 ? p.dangerFg : p.primary),
                        ),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 8),
                ],
                asyncView(
                  schedule,
                  (items) => items.isEmpty
                      ? Panel(child: Text('لا يوجد جدول دفعات', style: TextStyle(color: p.muted)))
                      : ScheduleTable(items, onTap: canEdit ? (it) => editInstallment(context, ref, it) : null),
                ),
                if (canEdit && (schedule.valueOrNull?.length ?? 0) > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('اضغط على أي قسط لتعديل تاريخه أو مبلغه.',
                        style: TextStyle(fontSize: 11.5, color: p.muted)),
                  ),
                const SizedBox(height: 18),
                asyncView(payments, (list) {
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SectionHeader('سجل الدفعات (${list.length})'),
                    const SizedBox(height: 6),
                    if (list.isEmpty)
                      Panel(child: Text('لم تُسجَّل دفعات بعد', style: TextStyle(color: p.muted)))
                    else
                      Panel(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                        child: Column(children: [
                          for (var i = 0; i < list.length; i++)
                            PaymentRow(list[i],
                                last: i == list.length - 1, onTap: () => showPaymentDetails(context, list[i])),
                        ]),
                      ),
                  ]);
                }),
              ],
            ),
          );
        }, onRetry: () => refreshAll(ref)),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary(this.c);
  final Contribution c;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: p.hero, borderRadius: BorderRadius.circular(20)),
      child: Row(children: [
        SizedBox(
          width: 96,
          height: 96,
          child: CustomPaint(
            painter: _Ring(c.progress, p.accent),
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${(c.progress * 100).round()}%',
                    style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                Text('محصّل', style: TextStyle(color: p.heroMuted, fontSize: 10)),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 18),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Figure('الإجمالي المستحق', '${money(c.totalDue)} ر.س',
                labelColor: p.heroMuted, valueColor: Colors.white, size: 18),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: Figure('حصل', money(c.paid), labelColor: p.heroMuted, valueColor: Colors.white, size: 15)),
              Expanded(
                  child: Figure('متبقي', money(c.remaining),
                      labelColor: p.heroMuted, valueColor: const Color(0xFFFFB27A), size: 15)),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring(this.value, this.color);
  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(5, 5, size.width - 10, size.height - 10);
    final track = Paint()
      ..color = Colors.white.withValues(alpha: 0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10;
    final bar = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, track);
    if (value > 0) canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * value, false, bar);
  }

  @override
  bool shouldRepaint(_Ring old) => old.value != value || old.color != color;
}

/// تغيير حالة المساهمة (للمالك)
class _StatusMenu extends ConsumerWidget {
  const _StatusMenu(this.c);
  final Contribution c;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> set(String status, String confirm) async {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(confirm),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تأكيد'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      try {
        await ref.read(repoProvider).setContributionStatus(c.id, status);
        refreshAll(ref);
      } catch (_) {
        if (context.mounted) showMessage(context, 'تعذّر تغيير الحالة', error: true);
      }
    }

    return PopupMenuButton<String>(
      tooltip: 'خيارات',
      onSelected: (v) => switch (v) {
        'completed' => set('completed', 'إغلاق المساهمة كمكتملة؟ لن تظهر ضمن المساهمات القائمة.'),
        'active' => set('active', 'إعادة فتح المساهمة؟'),
        'pending' => set('pending', 'إعادة المساهمة إلى بانتظار الاعتماد؟'),
        'cancelled' => set('cancelled', 'إلغاء المساهمة؟ تبقى محفوظة في السجل ولا تُحتسب في الإجماليات.'),
        _ => null,
      },
      itemBuilder: (_) => [
        if (c.status == 'active') const PopupMenuItem(value: 'completed', child: Text('إغلاق كمكتملة')),
        if (c.status == 'completed' || (c.status == 'cancelled' && c.approvedAt != null))
          const PopupMenuItem(value: 'active', child: Text('إعادة فتح')),
        if (c.status == 'cancelled' && c.approvedAt == null)
          const PopupMenuItem(value: 'pending', child: Text('إعادة إلى بانتظار الاعتماد')),
        if (c.status != 'cancelled') const PopupMenuItem(value: 'cancelled', child: Text('إلغاء المساهمة')),
      ],
    );
  }
}


/// تعديل تاريخ قسط أو مبلغه
Future<void> editInstallment(BuildContext context, WidgetRef ref, ScheduleItem it) async {
  if (it.id == null) return;
  final amount = TextEditingController(text: it.amount.toStringAsFixed(2));
  var due = it.dueDate;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text('القسط ${it.seq}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          InkWell(
            onTap: () async {
              final d = await showDatePicker(
                  context: ctx, initialDate: due, firstDate: DateTime(2015), lastDate: DateTime(2100));
              if (d != null) set(() => due = d);
            },
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'تاريخ الاستحقاق'),
              child: Text(date(due)),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'المبلغ (ر.س)'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(90, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    ),
  );
  final value = double.tryParse(amount.text.replaceAll(',', '').trim()) ?? 0;
  amount.dispose();
  if (ok != true || value <= 0) return;
  try {
    await ref.read(repoProvider).updateScheduleItem(it.id!, dueDate: due, amount: value);
    refreshAll(ref);
  } catch (_) {
    if (context.mounted) showMessage(context, 'تعذّر حفظ القسط', error: true);
  }
}

/// تغيير طريقة السداد (قبل تسجيل أي دفعة) فيُعاد توليد الجدول
Future<void> showScheduleSettings(BuildContext context, Contribution c) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ScheduleSettingsSheet(c),
    );

class _ScheduleSettingsSheet extends ConsumerStatefulWidget {
  const _ScheduleSettingsSheet(this.c);
  final Contribution c;

  @override
  ConsumerState<_ScheduleSettingsSheet> createState() => _ScheduleSettingsSheetState();
}

class _ScheduleSettingsSheetState extends ConsumerState<_ScheduleSettingsSheet> {
  late String _frequency = widget.c.paymentFrequency == 'custom' ? 'maturity' : widget.c.paymentFrequency;
  late String _method = widget.c.payoutMethod;
  late DateTime? _firstDue = widget.c.firstDueDate;
  bool _busy = false;

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await ref.read(repoProvider).changeScheduleSettings(widget.c.id,
          frequency: _frequency, method: _method, firstDueDate: _frequency == 'maturity' ? null : _firstDue);
      refreshAll(ref);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) showMessage(context, 'تعذّر الحفظ', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = widget.c;
    final preview = ScheduleCalc.build(
      amount: c.amount,
      rate: c.returnRate,
      start: c.startDate,
      months: c.durationMonths,
      frequency: _frequency,
      method: _method,
      firstDue: _frequency == 'maturity' ? null : _firstDue,
    );
    Widget chip(String label, bool on, VoidCallback tap) => ChoiceChip(
          label: Text(label),
          selected: on,
          showCheckmark: false,
          onSelected: (_) => tap(),
          selectedColor: p.hero,
          backgroundColor: p.surface,
          side: BorderSide(color: on ? p.hero : p.border),
          labelStyle: TextStyle(fontWeight: FontWeight.w600, color: on ? Colors.white : p.neutralFg),
        );
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        children: [
          const Text('طريقة السداد', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in Contribution.frequencies.entries)
              if (e.key != 'custom')
                chip(e.key == 'maturity' ? 'عند الاستحقاق' : e.value, _frequency == e.key,
                    () => setState(() => _frequency = e.key)),
          ]),
          if (_frequency != 'maturity') ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in Contribution.methods.entries)
                chip(e.value, _method == e.key, () => setState(() => _method = e.key)),
            ]),
            const SizedBox(height: 12),
            InkWell(
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _firstDue ?? (preview.isNotEmpty ? preview.first.dueDate : c.startDate),
                  firstDate: c.startDate,
                  lastDate: c.maturityDate,
                );
                if (d != null) setState(() => _firstDue = d);
              },
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'تاريخ أول دفعة'),
                child: Text(date(_firstDue ?? (preview.isNotEmpty ? preview.first.dueDate : c.startDate))),
              ),
            ),
          ],
          const SizedBox(height: 12),
          ScheduleTable(preview, preview: true, maxRows: 6),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'جارٍ الحفظ…' : 'حفظ الجدول')),
        ],
      ),
    );
  }
}
