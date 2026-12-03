import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/providers.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import 'owner_home_screen.dart';

/// آخر الدفعات المسجلة لكل المساهمين
class PaymentsScreen extends ConsumerWidget {
  const PaymentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final payments = ref.watch(recentPaymentsProvider);
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async => refreshAll(ref),
        child: asyncView(payments, (list) {
          final total = list.fold<double>(0, (s, x) => s + x.amount);
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
            children: [
              const Text('الدفعات', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('آخر ${list.length} دفعة · المجموع ${money(total)} ر.س',
                  style: TextStyle(fontSize: 12, color: p.muted)),
              const SizedBox(height: 14),
              if (list.isEmpty)
                const EmptyState(
                  icon: Icons.payments_outlined,
                  title: 'لا توجد دفعات بعد',
                  message: 'سجّل الدفعات من صفحة المساهمة',
                )
              else
                Panel(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                  child: Column(children: [
                    for (var i = 0; i < list.length; i++)
                      PaymentRow(list[i], showName: true, last: i == list.length - 1),
                  ]),
                ),
            ],
          );
        }, onRetry: () => refreshAll(ref)),
      ),
    );
  }
}
