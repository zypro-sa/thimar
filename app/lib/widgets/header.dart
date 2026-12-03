import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../core/theme_mode.dart';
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
