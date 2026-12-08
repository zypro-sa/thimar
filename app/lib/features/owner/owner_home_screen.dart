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
import '../../widgets/header.dart';

class OwnerHomeScreen extends ConsumerWidget {
  const OwnerHomeScreen({super.key});

  String _greeting() {
    final h = DateTime.now().hour;
    return h < 12 ? 'صباح الخير' : 'مساء الخير';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final profile = ref.watch(profileProvider).valueOrNull;
    final contributions = ref.watch(contributionsProvider);
    final investors = ref.watch(investorsProvider).valueOrNull ?? const <Investor>[];
    final payments = ref.watch(recentPaymentsProvider).valueOrNull ?? const <Payment>[];

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async => refreshAll(ref),
        child: asyncView(contributions, (all) {
          final live = all.where((c) => c.isCounted).toList();
          final pending = all.where((c) => c.isPending).toList();
          final open = live.where((c) => c.state() != DueState.completed).toList();
          final t = Totals(open);
          final due = open.where((c) => c.state() == DueState.soon || c.state() == DueState.overdue).toList()
            ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
            children: [
              AppHeader(
                subtitle: 'ثمار · ${_greeting()}',
                title: profile?.displayName ?? '',
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: p.hero, borderRadius: BorderRadius.circular(22)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('إجمالي المساهمات القائمة', style: TextStyle(fontSize: 13, color: p.heroMuted)),
                    const SizedBox(height: 4),
                    Text.rich(TextSpan(children: [
                      TextSpan(text: money(t.amount), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
                      const TextSpan(text: ' ر.س', style: TextStyle(fontSize: 15)),
                    ]), style: const TextStyle(color: Colors.white)),
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(child: Figure('المستحق مع العائد', money(t.totalDue), labelColor: p.heroMuted, valueColor: Colors.white)),
                      Expanded(child: Figure('المدفوع', money(t.paid), labelColor: p.heroMuted, valueColor: Colors.white)),
                      Expanded(child: Figure('المتبقي', money(t.remaining), labelColor: p.heroMuted, valueColor: const Color(0xFFFFB27A))),
                    ]),
                    const SizedBox(height: 14),
                    ProgressBar(t.progress, track: Colors.white.withValues(alpha: 0.18)),
                    const SizedBox(height: 6),
                    Text('تم سداد ${(t.progress * 100).round()}% من إجمالي المستحق',
                        style: TextStyle(fontSize: 11, color: p.heroMuted)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: _Stat(value: '${investors.length}', label: 'مساهماً')),
                const SizedBox(width: 10),
                Expanded(child: _Stat(value: '${open.length}', label: 'مساهمة نشطة')),
                const SizedBox(width: 10),
                Expanded(child: _Stat(value: '${due.length}', label: 'تستحق خلال 30 يوماً', highlight: due.isNotEmpty)),
              ]),
              if (pending.isNotEmpty) ...[
                const SizedBox(height: 18),
                SectionHeader('بانتظار الاعتماد (${pending.length})'),
                const SizedBox(height: 6),
                for (final c in pending.take(5)) ...[
                  ContributionTile(c),
                  const SizedBox(height: 10),
                ],
              ],
              const SizedBox(height: 18),
              const SectionHeader('استحقاقات قريبة'),
              const SizedBox(height: 6),
              if (due.isEmpty)
                Panel(child: Text('لا توجد مساهمات تستحق خلال الثلاثين يوماً القادمة', style: TextStyle(color: p.muted)))
              else
                for (final c in due.take(5)) ...[
                  ContributionTile(c),
                  const SizedBox(height: 10),
                ],
              if (all.isEmpty) ...[
                const SizedBox(height: 8),
                EmptyState(
                  icon: Icons.handshake_outlined,
                  title: 'لا توجد مساهمات بعد',
                  message: 'ابدأ بإضافة مساهم، ثم سجّل مساهمته',
                  action: ref.watch(canProvider(Perm.investorsAdd)) ? 'إضافة مساهم' : null,
                  onAction: () => context.push('/investors/new'),
                ),
              ],
              if (payments.isNotEmpty) ...[
                const SizedBox(height: 8),
                const SectionHeader('آخر الدفعات'),
                const SizedBox(height: 6),
                Panel(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                  child: Column(children: [
                    for (var i = 0; i < payments.length && i < 3; i++)
                      PaymentRow(payments[i], showName: true, last: i == 2 || i == payments.length - 1),
                  ]),
                ),
              ],
            ],
          );
        }, onRetry: () => refreshAll(ref)),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.highlight = false});
  final String value, label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Panel(
      padding: const EdgeInsets.all(12),
      color: highlight ? p.warnBg : null,
      borderColor: highlight ? p.warnBg : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: highlight ? p.warnFg : null)),
        Text(label, maxLines: 2, style: TextStyle(fontSize: 12, color: highlight ? p.warnFg : p.muted)),
      ]),
    );
  }
}

/// بطاقة مساهمة مختصرة (الاسم، المتبقي، الاستحقاق، الحالة)
class ContributionTile extends StatelessWidget {
  const ContributionTile(this.c, {super.key, this.showName = true});
  final Contribution c;
  final bool showName;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Panel(
      onTap: () => context.push('/contributions/${c.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(children: [
        Avatar(showName ? c.investorName : money(c.amount), size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(showName ? c.investorName : '${money(c.amount)} ر.س',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            Text(
                c.hasSchedule
                    ? 'القسط ${money(c.dueAmount)} ر.س · ${date(c.dueDate)}'
                    : 'المتبقي ${money(c.remaining)} ر.س · ${date(c.dueDate)}',
                style: TextStyle(fontSize: 12, color: p.muted)),
          ]),
        ),
        StatusChip.forContribution(context, c),
      ]),
    );
  }
}

/// صف دفعة
class PaymentRow extends StatelessWidget {
  const PaymentRow(this.pay, {super.key, this.showName = false, this.last = false, this.onTap});
  final Payment pay;
  final bool showName, last;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final negative = pay.amount < 0;
    return InkWell(
      onTap: onTap ?? () => context.push('/contributions/${pay.contributionId}'),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: p.divider))),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(showName ? (pay.investorName ?? pay.kindLabel) : pay.kindLabel,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              Text('${showName ? '${pay.kindLabel} · ' : ''}${date(pay.paidOn)} · ${pay.methodLabel}',
                  style: TextStyle(fontSize: 12, color: p.muted)),
            ]),
          ),
          if (pay.hasReceipt) ...[
            Icon(Icons.attach_file, size: 16, color: p.muted, semanticLabel: 'مرفق إثبات'),
            const SizedBox(width: 4),
          ],
          Text(
            '${negative ? '−' : '+'} ${money(pay.amount.abs())}',
            textDirection: TextDirection.ltr,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: negative ? p.dangerFg : p.success),
          ),
        ]),
      ),
    );
  }
}
