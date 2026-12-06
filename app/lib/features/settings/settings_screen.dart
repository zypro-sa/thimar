import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/theme_mode.dart';
import '../../data/providers.dart';
import '../../widgets/common.dart';
import '../../widgets/logo.dart';

/// الإعدادات: الوضع النهاري/الليلي، تغيير كلمة المرور، تسجيل الخروج
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key, this.embedded = false});
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final mode = ref.watch(themeModeProvider);
    final user = Supabase.instance.client.auth.currentUser;
    final profile = ref.watch(profileProvider).valueOrNull;
    final isOwner = profile?.isOwner ?? false;
    final isStaff = profile?.isStaff ?? false;

    final body = ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        if (embedded) ...[
          Text(isStaff ? 'المزيد' : 'حسابي', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
        ],
        Panel(
          onTap: () => context.push('/more/profile'),
          child: Row(children: [
            Avatar(profile?.displayName ?? (user?.email ?? ''), size: 48, filled: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  (profile?.fullName?.isNotEmpty ?? false) ? profile!.fullName! : 'أضف اسمك',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: (profile?.fullName?.isNotEmpty ?? false) ? null : p.accentText,
                  ),
                ),
                Text(profile?.email ?? user?.email ?? '',
                    textDirection: TextDirection.ltr, style: TextStyle(fontSize: 12, color: p.muted)),
                Text(profile == null ? '' : profile.roleLabel, style: TextStyle(fontSize: 12, color: p.muted)),
              ]),
            ),
            Text('تعديل', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.primary)),
            Icon(Icons.chevron_left, color: p.muted),
          ]),
        ),
        const SizedBox(height: 18),
        const SectionHeader('المظهر'),
        const SizedBox(height: 6),
        SegmentedButton<ThemeMode>(
          segments: const [
            ButtonSegment(value: ThemeMode.light, label: Text('نهاري'), icon: Icon(Icons.light_mode_outlined)),
            ButtonSegment(value: ThemeMode.dark, label: Text('ليلي'), icon: Icon(Icons.dark_mode_outlined)),
            ButtonSegment(value: ThemeMode.system, label: Text('تلقائي'), icon: Icon(Icons.brightness_auto_outlined)),
          ],
          selected: {mode},
          onSelectionChanged: (s) => ref.read(themeModeProvider.notifier).set(s.first),
        ),
        const SizedBox(height: 18),
        if ((profile?.can(Perm.teamView) ?? false) || (profile?.can(Perm.agreementEdit) ?? false)) ...[
          const SectionHeader('الإدارة'),
          const SizedBox(height: 6),
          Panel(
            padding: EdgeInsets.zero,
            child: Column(children: [
              if (profile?.can(Perm.teamView) ?? false)
                ListTile(
                  leading: const Icon(Icons.groups_outlined),
                  title: const Text('الفريق والصلاحيات'),
                  subtitle: Text('الأعضاء وأدوارهم وما يستطيع كل منهم فعله', style: TextStyle(fontSize: 12, color: p.muted)),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => context.push('/more/team'),
                ),
              if ((profile?.can(Perm.teamView) ?? false) && (profile?.can(Perm.agreementEdit) ?? false))
                Divider(color: p.divider, height: 1),
              if (profile?.can(Perm.agreementEdit) ?? false)
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('قالب الاتفاقية'),
                  subtitle: Text('البنود الثابتة والمتغيرة لاتفاقية كل مساهمة', style: TextStyle(fontSize: 12, color: p.muted)),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => context.push('/more/agreement'),
                ),
            ]),
          ),
          const SizedBox(height: 18),
        ],
        const SectionHeader('الإشعارات'),
        const SizedBox(height: 6),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.notifications_none_rounded),
              title: const Text('الإشعارات'),
              subtitle: Text('${ref.watch(unreadCountProvider)} غير مقروء', style: TextStyle(fontSize: 12, color: p.muted)),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => context.push('/notifications'),
            ),
            Divider(color: p.divider, height: 1),
            ListTile(
              leading: const Icon(Icons.tune),
              title: const Text('إعدادات الإشعارات'),
              subtitle: Text(isOwner ? 'مواعيد التنبيه قبل الاستحقاق ومن يصله' : 'تفعيل الإشعارات على هذا الجهاز',
                  style: TextStyle(fontSize: 12, color: p.muted)),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => context.push('/more/notifications'),
            ),
          ]),
        ),
        const SizedBox(height: 18),
        const SectionHeader('الأمان'),
        const SizedBox(height: 6),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.lock_outline),
              title: const Text('تغيير كلمة المرور'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => _changePassword(context),
            ),
            Divider(color: p.divider, height: 1),
            ListTile(
              leading: Icon(Icons.logout, color: p.dangerFg),
              title: Text('تسجيل الخروج', style: TextStyle(color: p.dangerFg)),
              onTap: () => Supabase.instance.client.auth.signOut(),
            ),
          ]),
        ),
        const SizedBox(height: 32),
        const Center(child: AfnaarMark(width: 64)),
        const SizedBox(height: 6),
        Center(child: Text('ثمار · من أفنار', style: TextStyle(fontSize: 12, color: p.muted))),
      ],
    );

    if (embedded) return SafeArea(child: body);
    return Scaffold(appBar: AppBar(title: const Text('الإعدادات')), body: SafeArea(child: body));
  }

  Future<void> _changePassword(BuildContext context) async {
    final a = TextEditingController();
    final b = TextEditingController();
    final form = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تغيير كلمة المرور'),
        content: Form(
          key: form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: a,
              obscureText: true,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة'),
              validator: (v) => (v == null || v.length < 8) ? '8 أحرف على الأقل' : null,
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: b,
              obscureText: true,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور'),
              validator: (v) => v != a.text ? 'غير متطابقة' : null,
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(ctx, true);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    final password = a.text;
    a.dispose();
    b.dispose();
    if (ok != true) return;
    try {
      await Supabase.instance.client.auth.updateUser(UserAttributes(password: password));
      if (context.mounted) showMessage(context, 'تم تغيير كلمة المرور');
    } catch (_) {
      if (context.mounted) showMessage(context, 'تعذّر تغيير كلمة المرور', error: true);
    }
  }
}
