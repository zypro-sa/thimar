import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';
import '../core/theme_mode.dart';
import '../data/providers.dart';
import 'logo.dart';

/// رأس الشاشة الرئيسية: الشعار، التحية، الاسم، وزر الوضع النهاري/الليلي
class AppHeader extends ConsumerWidget {
  const AppHeader({super.key, required this.subtitle, required this.title});
  final String subtitle, title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Row(children: [
      const AfnaarMark(width: 44),
      const SizedBox(width: 10),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(subtitle, style: TextStyle(fontSize: 13, color: p.muted)),
          Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis),
        ]),
      ),
      _HeaderButton(
        tooltip: 'الإشعارات',
        icon: Icons.notifications_none_rounded,
        badge: ref.watch(unreadCountProvider),
        onPressed: () => context.push('/notifications'),
      ),
      const SizedBox(width: 8),
      Material(
        color: p.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.border)),
        child: IconButton(
          tooltip: dark ? 'الوضع النهاري' : 'الوضع الليلي',
          icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, color: p.text),
          onPressed: () => ref.read(themeModeProvider.notifier).toggle(Theme.of(context).brightness),
        ),
      ),
    ]);
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({required this.tooltip, required this.icon, required this.onPressed, this.badge = 0});
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Stack(clipBehavior: Clip.none, children: [
      Material(
        color: p.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.border)),
        child: IconButton(
          tooltip: badge > 0 ? '$tooltip ($badge غير مقروء)' : tooltip,
          icon: Icon(icon, color: p.text),
          onPressed: onPressed,
        ),
      ),
      if (badge > 0)
        PositionedDirectional(
          top: -4,
          end: -4,
          child: Container(
            constraints: const BoxConstraints(minWidth: 20),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: p.accent,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: p.bg, width: 2),
            ),
            child: Text(
              badge > 99 ? '99+' : '$badge',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: p.onAccent),
            ),
          ),
        ),
    ]);
  }
}
