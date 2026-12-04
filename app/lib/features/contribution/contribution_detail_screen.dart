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
                _Summary(c),
                const SizedBox(height: 12),
                Panel(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: Column(children: [
                    InfoRow('مبلغ المساهمة', '${money(c.amount)} ر.س'),
                    InfoRow('تاريخ المساهمة', date(c.startDate)),
                    InfoRow('نسبة العائد السنوية', '${money(c.returnRate)}%'),
                    InfoRow('مدة المساهمة', months(c.durationMonths)),
                    InfoRow('تاريخ الاستحقاق', date(c.maturityDate)),
                    InfoRow('قيمة العائد', '${money(c.returnAmount)} ر.س'),
                    InfoRow('الإجمالي المستحق', '${money(c.totalDue)} ر.س', last: c.notes == null),
                    if (c.notes != null) InfoRow('ملاحظات', c.notes!, last: true),
                  ]),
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
        'cancelled' => set('cancelled', 'إلغاء المساهمة؟ تبقى محفوظة في السجل ولا تُحتسب في الإجماليات.'),
        _ => null,
      },
      itemBuilder: (_) => [
        if (c.status != 'completed') const PopupMenuItem(value: 'completed', child: Text('إغلاق كمكتملة')),
        if (c.status != 'active') const PopupMenuItem(value: 'active', child: Text('إعادة فتح')),
        if (c.status != 'cancelled') const PopupMenuItem(value: 'cancelled', child: Text('إلغاء المساهمة')),
      ],
    );
  }
}
