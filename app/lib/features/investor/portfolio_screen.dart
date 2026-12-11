import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import '../../widgets/header.dart';

/// ما يراه المساهم: مساهماته وكم حصل وكم بقي له
class PortfolioScreen extends ConsumerWidget {
  const PortfolioScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final me = ref.watch(myInvestorProvider);
    final contributions = ref.watch(contributionsProvider);

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async => refreshAll(ref),
        child: asyncView(me, (inv) {
          if (inv == null) {
            return ListView(padding: const EdgeInsets.all(20), children: const [
              AppHeader(subtitle: 'ثمار', title: 'أهلاً بك'),
              EmptyState(
                icon: Icons.link_off,
                title: 'حسابك غير مرتبط بسجل مساهم',
                message: 'تواصل مع مؤسسة أفنار لربط حسابك',
              ),
            ]);
          }
          return asyncView(contributions, (all) {
            final live = all.where((c) => c.status != 'cancelled').toList();
            final open = live.where((c) => c.isCounted && c.state() != DueState.completed).toList()
              ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
            final t = Totals(live.where((c) => c.isCounted).toList());
            final next = open.isEmpty ? null : open.first;
            final count = live.length;
            final toSign = live.where((c) => c.isPending && c.isSentForSigning).toList();

            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                AppHeader(subtitle: 'ثمار · أهلاً بك', title: inv.fullName),
                const SizedBox(height: 16),
                for (final c in toSign) ...[
                  Panel(
                    color: p.soonBg,
                    borderColor: p.soonBg,
                    onTap: () => context.push('/contributions/${c.id}'),
                    child: Row(children: [
                      Icon(Icons.draw_outlined, color: p.soonFg),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('عقد رقم ${c.contractRef} بانتظار توقيعك',
                              style: TextStyle(fontWeight: FontWeight.w700, color: p.soonFg)),
                          Text('مساهمة بمبلغ ${money(c.amount)} ر.س · اضغط للمراجعة والتوقيع',
                              style: TextStyle(fontSize: 12, color: p.soonFg)),
                        ]),
                      ),
                      Icon(Icons.chevron_left, color: p.soonFg),
                    ]),
                  ),
                  const SizedBox(height: 12),
                ],
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(color: p.hero, borderRadius: BorderRadius.circular(22)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text('إجمالي مساهماتي', style: TextStyle(fontSize: 13, color: p.heroMuted))),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(999)),
                        child: Text(
                          count == 1 ? 'مساهمة واحدة' : (count == 2 ? 'مساهمتان' : '$count مساهمات'),
                          style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 4),
                    Text.rich(TextSpan(children: [
                      TextSpan(text: money(t.amount), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
                      const TextSpan(text: ' ر.س', style: TextStyle(fontSize: 15)),
                    ]), style: const TextStyle(color: Colors.white)),
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(child: _HeroBox('حصلت', money(t.paid))),
                      const SizedBox(width: 10),
                      Expanded(child: _HeroBox('المتبقي لي', money(t.remaining), highlight: true)),
                    ]),
                    if (next != null) ...[
                      const SizedBox(height: 14),
                      Row(children: [
                        const Icon(Icons.event_outlined, size: 16, color: Color(0xFFFFB27A)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            next.hasSchedule
                                ? 'دفعتك القادمة ${money(next.dueAmount)} ر.س · ${date(next.dueDate)} · ${daysLabel(next.daysToMaturity())}'
                                : 'الاستحقاق القادم ${date(next.dueDate)} · ${daysLabel(next.daysToMaturity())}',
                            style: TextStyle(fontSize: 12, color: p.heroMuted),
                          ),
                        ),
                      ]),
                    ],
                  ]),
                ),
                const SizedBox(height: 18),
                const SectionHeader('مساهماتي'),
                const SizedBox(height: 6),
                if (live.isEmpty)
                  Panel(child: Text('لا توجد مساهمات مسجلة باسمك بعد', style: TextStyle(color: p.muted)))
                else
                  for (var i = 0; i < live.length; i++) ...[
                    _ContributionCard(live[i], number: i + 1),
                    const SizedBox(height: 10),
                  ],
              ],
            );
          }, onRetry: () => refreshAll(ref));
        }, onRetry: () => refreshAll(ref)),
      ),
    );
  }
}

class _HeroBox extends StatelessWidget {
  const _HeroBox(this.label, this.value, {this.highlight = false});
  final String label, value;
  final bool highlight;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration:
            BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
        child: Figure(label, value,
            labelColor: context.palette.heroMuted,
            valueColor: highlight ? const Color(0xFFFFB27A) : Colors.white,
            size: 17),
      );
}

class _ContributionCard extends StatelessWidget {
  const _ContributionCard(this.c, {required this.number});
  final Contribution c;
  final int number;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Panel(
      onTap: () => context.push('/contributions/${c.id}'),
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('المساهمة #$number', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
          StatusChip.forContribution(context, c),
        ]),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Figure('مبلغ المساهمة', money(c.amount), size: 13)),
          Expanded(child: Figure('تاريخ المساهمة', date(c.startDate), size: 13)),
          Expanded(child: Figure('العائد السنوي', '${money(c.returnRate)}%', size: 13)),
        ]),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Figure('مدة المساهمة', months(c.durationMonths), size: 13)),
          Expanded(child: Figure('تاريخ الاستحقاق', date(c.maturityDate), size: 13)),
          Expanded(child: Figure('الإجمالي المستحق', money(c.totalDue), size: 13)),
        ]),
        const SizedBox(height: 8),
        Text('طريقة السداد: ${c.scheduleLabel}', style: TextStyle(fontSize: 12, color: p.muted)),
        if (c.hasSchedule && c.remaining > 0)
          Text('الدفعة القادمة: ${money(c.dueAmount)} ر.س في ${date(c.dueDate)}',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.primary)),
        const SizedBox(height: 8),
        Row(children: [
          Text('حصل ${money(c.paid)}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.success)),
          const Spacer(),
          Text('متبقي ${money(c.remaining)}',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.accentText)),
        ]),
        const SizedBox(height: 6),
        ProgressBar(c.progress),
      ]),
    );
  }
}
