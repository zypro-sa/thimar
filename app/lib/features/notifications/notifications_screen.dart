import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';

/// قائمة الإشعارات: الضغط على إشعار يفتح المساهمة المعنية ويعلّمه كمقروء
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(notificationsProvider);
    final unread = ref.watch(unreadCountProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('الإشعارات'),
        actions: [
          IconButton(
            tooltip: 'إعدادات الإشعارات',
            icon: const Icon(Icons.tune),
            onPressed: () => context.push('/more/notifications'),
          ),
        ],
      ),
      body: SafeArea(
        child: asyncView(list, (items) {
          if (items.isEmpty) {
            return ListView(children: [
              EmptyState(
                icon: Icons.notifications_none_rounded,
                title: 'لا توجد إشعارات بعد',
                message: 'تصلك هنا تنبيهات مواعيد الاستحقاق والدفعات المسجلة',
                action: 'إعدادات الإشعارات',
                onAction: () => context.push('/more/notifications'),
              ),
            ]);
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              if (unread > 0)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    onPressed: () => ref.read(repoProvider).markAllRead(),
                    icon: const Icon(Icons.done_all, size: 18),
                    label: const Text('تعليم الكل كمقروء'),
                  ),
                ),
              for (final n in items) ...[
                _NotificationTile(n),
                const SizedBox(height: 8),
              ],
            ],
          );
        }, onRetry: () => ref.invalidate(notificationsProvider)),
      ),
    );
  }
}

class _NotificationTile extends ConsumerWidget {
  const _NotificationTile(this.n);
  final AppNotification n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final (icon, bg, fg) = switch (n.kind) {
      'due' => (Icons.event_outlined, p.warnBg, p.warnFg),
      'installment' => (Icons.calendar_month_outlined, p.soonBg, p.soonFg),
      'overdue' => (Icons.warning_amber_rounded, p.dangerBg, p.dangerFg),
      'payment' => (Icons.payments_outlined, p.okBg, p.okFg),
      'approval' => (Icons.verified_outlined, p.avatarBg, p.primary),
      _ => (Icons.notifications_none_rounded, p.neutralBg, p.neutralFg),
    };
    return Panel(
      color: n.isRead ? null : p.avatarBg,
      borderColor: n.isRead ? null : p.avatarBg,
      padding: const EdgeInsets.all(12),
      onTap: () {
        if (!n.isRead) ref.read(repoProvider).markRead(n.id);
        if (n.url != null && n.url!.startsWith('/')) context.push(n.url!);
      },
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: fg, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(n.title, style: TextStyle(fontSize: 14, fontWeight: n.isRead ? FontWeight.w500 : FontWeight.w700)),
            if (n.body != null) ...[
              const SizedBox(height: 2),
              Text(n.body!, style: TextStyle(fontSize: 12.5, color: p.muted)),
            ],
            const SizedBox(height: 4),
            Text(_when(n.createdAt), style: TextStyle(fontSize: 11, color: p.muted)),
          ]),
        ),
        if (!n.isRead)
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
          ),
      ]),
    );
  }

  String _when(DateTime d) {
    final now = DateTime.now();
    final diff = now.difference(d);
    if (diff.inMinutes < 1) return 'الآن';
    if (diff.inMinutes < 60) return 'قبل ${diff.inMinutes} دقيقة';
    if (diff.inHours < 24 && d.day == now.day) {
      return 'اليوم ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    }
    return date(d);
  }
}
