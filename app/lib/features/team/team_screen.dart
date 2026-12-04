import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';

const _errors = {
  'email_already_registered': 'يوجد حساب بهذا البريد مسبقاً',
  'invalid_email': 'البريد غير صحيح',
  'weak_password': 'كلمة المرور قصيرة (8 أحرف على الأقل)',
  'forbidden': 'ليست لديك صلاحية لهذا الإجراء',
  'cannot_change_self': 'لا يمكنك إيقاف حسابك',
  'cannot_disable_owner': 'لا يمكن إيقاف حساب المالك',
};

String _errorText(Object e, String fallback) {
  final s = e.toString();
  for (final entry in _errors.entries) {
    if (s.contains(entry.key)) return entry.value;
  }
  if (s.contains('بنفسك') || s.contains('للمالك فقط')) return s.replaceAll(RegExp(r'^.*?: '), '');
  return fallback;
}

String _tempPassword() {
  const chars = 'ABCDEFGHJKMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789';
  final r = Random.secure();
  return List.generate(10, (_) => chars[r.nextInt(chars.length)]).join();
}

Future<void> _showCredentials(BuildContext context, String email, String password) => showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('بيانات الدخول'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('أرسل هذه البيانات للعضو، واطلب منه تغيير كلمة المرور بعد أول دخول:'),
          const SizedBox(height: 12),
          SelectableText('الرابط: thimar.zypro.sa\nالبريد: $email\nكلمة المرور المؤقتة: $password',
              style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(
                  text: 'بيانات دخولك إلى تطبيق ثمار:\nالرابط: https://thimar.zypro.sa\nالبريد: $email\nكلمة المرور المؤقتة: $password'));
              Navigator.pop(ctx);
            },
            child: const Text('نسخ وإغلاق'),
          ),
        ],
      ),
    );

// =====================================================================
// قائمة الفريق
// =====================================================================
class TeamScreen extends ConsumerWidget {
  const TeamScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final team = ref.watch(teamProvider);
    final me = ref.watch(profileProvider).valueOrNull;
    final canAdd = me?.can(Perm.teamAdd) ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text('الفريق والصلاحيات')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async => ref.invalidate(teamProvider),
          child: asyncView(team, (list) {
            final active = list.where((m) => m.isActive).toList();
            final inactive = list.where((m) => !m.isActive).toList();
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                if (canAdd) ...[
                  FilledButton.icon(
                    onPressed: () => showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => const _AddMemberSheet(),
                    ),
                    icon: const Icon(Icons.person_add_alt_1),
                    label: const Text('إضافة عضو'),
                  ),
                  const SizedBox(height: 14),
                ],
                Row(children: [
                  for (final r in ['owner', 'manager', 'employee']) ...[
                    if (r != 'owner') const SizedBox(width: 8),
                    Expanded(
                      child: Panel(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Column(children: [
                          Text('${active.where((m) => m.role == r).length}',
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                          Text(Perm.roles[r]!, style: TextStyle(fontSize: 12, color: p.muted)),
                        ]),
                      ),
                    ),
                  ],
                ]),
                const SizedBox(height: 14),
                Panel(
                  padding: EdgeInsets.zero,
                  child: Column(children: [
                    for (var i = 0; i < active.length; i++) ...[
                      if (i > 0) Divider(height: 1, color: p.divider),
                      _MemberTile(active[i], isMe: active[i].id == me?.id),
                    ],
                  ]),
                ),
                if (inactive.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Text('موقوفون', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.muted)),
                  const SizedBox(height: 8),
                  Panel(
                    padding: EdgeInsets.zero,
                    child: Column(children: [
                      for (var i = 0; i < inactive.length; i++) ...[
                        if (i > 0) Divider(height: 1, color: p.divider),
                        _MemberTile(inactive[i], isMe: false),
                      ],
                    ]),
                  ),
                ],
                const SizedBox(height: 18),
                Text(
                  'المساهمون لا يظهرون هنا: لكل مساهم حساب منفصل يرى فيه مساهماته فقط، '
                  'ويُنشأ من ملفه في تبويب المساهمين.',
                  style: TextStyle(fontSize: 12, color: p.muted, height: 1.6),
                ),
              ],
            );
          }, onRetry: () => ref.invalidate(teamProvider)),
        ),
      ),
    );
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile(this.m, {required this.isMe});
  final Profile m;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (bg, fg) = switch (m.role) {
      'owner' => (p.hero, Colors.white),
      'manager' => (p.okBg, p.okFg),
      _ => (p.neutralBg, p.neutralFg),
    };
    return ListTile(
      onTap: () => context.push('/more/team/${m.id}'),
      leading: Avatar(m.displayName, size: 40, filled: m.role == 'owner'),
      title: Row(children: [
        Flexible(child: Text(m.displayName, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
        if (isMe) Text('  (أنت)', style: TextStyle(fontSize: 12, color: p.muted)),
      ]),
      subtitle: Text(m.jobTitle ?? m.email ?? '', style: TextStyle(fontSize: 12, color: p.muted)),
      trailing: StatusChip(label: m.isActive ? m.roleLabel : 'موقوف', bg: m.isActive ? bg : p.dangerBg, fg: m.isActive ? fg : p.dangerFg),
    );
  }
}

// =====================================================================
// إضافة عضو
// =====================================================================
class _AddMemberSheet extends ConsumerStatefulWidget {
  const _AddMemberSheet();

  @override
  ConsumerState<_AddMemberSheet> createState() => _AddMemberSheetState();
}

class _AddMemberSheetState extends ConsumerState<_AddMemberSheet> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _job = TextEditingController();
  final _phone = TextEditingController();
  String _role = 'employee';
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _email, _job, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final password = _tempPassword();
    final email = _email.text.trim().toLowerCase();
    setState(() => _busy = true);
    try {
      await ref.read(repoProvider).teamAdmin({
        'action': 'create',
        'name': _name.text.trim(),
        'email': email,
        'role': _role,
        'job_title': _job.text.trim(),
        'phone': _phone.text.trim(),
        'password': password,
      });
      ref.invalidate(teamProvider);
      if (!mounted) return;
      final nav = Navigator.of(context);
      final ctx = nav.context;
      nav.pop();
      await _showCredentials(ctx, email, password);
    } catch (e) {
      if (mounted) showMessage(context, _errorText(e, 'تعذّرت إضافة العضو'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              const Text('إضافة عضو للفريق', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'الاسم'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'الاسم مطلوب' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'البريد الإلكتروني (للدخول)'),
                validator: (v) => (v == null || !v.contains('@')) ? 'اكتب بريداً صحيحاً' : null,
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: TextFormField(controller: _job, decoration: const InputDecoration(labelText: 'المسمى الوظيفي'))),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'الجوال'),
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              Text('الدور', style: TextStyle(fontSize: 13, color: p.neutralFg)),
              const SizedBox(height: 8),
              for (final r in ['manager', 'employee']) ...[
                _RoleOption(
                  role: r,
                  selected: _role == r,
                  onTap: () => setState(() => _role = r),
                ),
                const SizedBox(height: 8),
              ],
              Text('تستطيع تخصيص صلاحياته بعد الإضافة.', style: TextStyle(fontSize: 12, color: p.muted)),
              const SizedBox(height: 16),
              FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'جارٍ الإضافة…' : 'إضافة وإنشاء كلمة مرور')),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleOption extends StatelessWidget {
  const _RoleOption({required this.role, required this.selected, required this.onTap});
  final String role;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Panel(
      onTap: onTap,
      color: selected ? p.avatarBg : null,
      borderColor: selected ? p.primary : null,
      padding: const EdgeInsets.all(12),
      child: Row(children: [
        Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off, color: selected ? p.primary : p.muted),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(Perm.roles[role]!, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(Perm.roleNotes[role] ?? '', style: TextStyle(fontSize: 12, color: p.muted)),
          ]),
        ),
      ]),
    );
  }
}

// =====================================================================
// صفحة العضو: الدور والصلاحيات والإجراءات
// =====================================================================
class MemberScreen extends ConsumerWidget {
  const MemberScreen({super.key, required this.userId});
  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final team = ref.watch(teamProvider);
    final me = ref.watch(profileProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('العضو')),
      body: SafeArea(
        child: asyncView(team, (list) {
          final m = list.where((x) => x.id == userId).firstOrNull;
          if (m == null) return const Center(child: Text('العضو غير موجود'));
          final isMe = m.id == me?.id;
          final canEdit = (me?.can(Perm.teamEdit) ?? false) && !isMe && (!m.isOwner || (me?.isOwner ?? false));
          final editablePerms = canEdit && !m.isOwner;

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Panel(
                child: Row(children: [
                  Avatar(m.displayName, size: 52, filled: true),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(m.displayName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                      if (m.jobTitle != null) Text(m.jobTitle!, style: TextStyle(fontSize: 12, color: p.muted)),
                      Text(m.email ?? '', textDirection: TextDirection.ltr, style: TextStyle(fontSize: 12, color: p.muted)),
                      if (m.phone != null)
                        Text(m.phone!, textDirection: TextDirection.ltr, style: TextStyle(fontSize: 12, color: p.muted)),
                    ]),
                  ),
                  StatusChip(
                    label: m.isActive ? m.roleLabel : 'موقوف',
                    bg: m.isActive ? p.avatarBg : p.dangerBg,
                    fg: m.isActive ? p.primary : p.dangerFg,
                  ),
                ]),
              ),
              if (isMe) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => context.push('/more/profile'),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('تعديل بياناتي'),
                ),
                const SizedBox(height: 6),
                Text('لا يمكنك تعديل دورك أو صلاحياتك بنفسك.', style: TextStyle(fontSize: 12, color: p.muted)),
              ],
              const SizedBox(height: 18),
              if (m.isOwner)
                Panel(
                  child: Text('المالك لديه كل الصلاحيات دائماً، ولا يمكن تقييده أو إيقافه.',
                      style: TextStyle(color: p.muted, height: 1.6)),
                )
              else ...[
                const SectionHeader('الدور'),
                const SizedBox(height: 6),
                for (final r in ['manager', 'employee']) ...[
                  _RoleOption(
                    role: r,
                    selected: m.role == r,
                    onTap: !editablePerms || m.role == r ? null : () => _changeRole(context, ref, m, r),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 12),
                Row(children: [
                  const Expanded(child: SectionHeader('الصلاحيات')),
                  if (m.permissions.isNotEmpty && editablePerms)
                    TextButton(
                      onPressed: () => _savePerms(context, ref, m, {}),
                      child: const Text('إرجاع للافتراضي'),
                    ),
                ]),
                Text('الافتراضي حسب الدور، وما تغيّره يظهر بإطار برتقالي.', style: TextStyle(fontSize: 12, color: p.muted)),
                const SizedBox(height: 10),
                for (final mod in Perm.modules) ...[
                  _PermissionCard(member: m, module: mod, editable: editablePerms),
                  const SizedBox(height: 8),
                ],
              ],
              if (canEdit) ...[
                const SizedBox(height: 18),
                const SectionHeader('الإجراءات'),
                const SizedBox(height: 6),
                Panel(
                  padding: EdgeInsets.zero,
                  child: Column(children: [
                    ListTile(
                      leading: const Icon(Icons.edit_outlined),
                      title: const Text('تعديل البيانات'),
                      onTap: () => showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        builder: (_) => _EditMemberSheet(m),
                      ),
                    ),
                    Divider(height: 1, color: p.divider),
                    ListTile(
                      leading: const Icon(Icons.lock_reset),
                      title: const Text('إنشاء كلمة مرور جديدة'),
                      onTap: () => _resetPassword(context, ref, m),
                    ),
                    if (!m.isOwner) ...[
                      Divider(height: 1, color: p.divider),
                      ListTile(
                        leading: Icon(m.isActive ? Icons.block : Icons.check_circle_outline,
                            color: m.isActive ? p.dangerFg : p.success),
                        title: Text(m.isActive ? 'إيقاف الحساب' : 'إعادة تفعيل الحساب',
                            style: TextStyle(color: m.isActive ? p.dangerFg : p.success)),
                        subtitle: Text(m.isActive ? 'يُمنع من الدخول فوراً، وتبقى بياناته' : 'يستطيع الدخول من جديد',
                            style: TextStyle(fontSize: 12, color: p.muted)),
                        onTap: () => _toggleActive(context, ref, m),
                      ),
                    ],
                  ]),
                ),
              ],
            ],
          );
        }, onRetry: () => ref.invalidate(teamProvider)),
      ),
    );
  }

  Future<void> _savePerms(BuildContext context, WidgetRef ref, Profile m, Map<String, bool> overrides) async {
    try {
      await ref.read(repoProvider).setMemberPermissions(m.id, overrides);
      ref.invalidate(teamProvider);
    } catch (e) {
      if (context.mounted) showMessage(context, _errorText(e, 'تعذّر حفظ الصلاحيات'), error: true);
    }
  }

  Future<void> _changeRole(BuildContext context, WidgetRef ref, Profile m, String role) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text('تغيير دور ${m.displayName} إلى «${Perm.roles[role]}»؟ تعود صلاحياته إلى افتراضيات الدور الجديد.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(90, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تغيير'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(repoProvider).setMemberRole(m.id, role);
      ref.invalidate(teamProvider);
    } catch (e) {
      if (context.mounted) showMessage(context, _errorText(e, 'تعذّر تغيير الدور'), error: true);
    }
  }

  Future<void> _resetPassword(BuildContext context, WidgetRef ref, Profile m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text('إنشاء كلمة مرور مؤقتة جديدة لـ ${m.displayName}؟ لن تعمل كلمة المرور الحالية بعدها.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(90, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إنشاء'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final password = _tempPassword();
    try {
      await ref.read(repoProvider).teamAdmin({'action': 'set_password', 'user_id': m.id, 'password': password});
      if (context.mounted) await _showCredentials(context, m.email ?? '', password);
    } catch (e) {
      if (context.mounted) showMessage(context, _errorText(e, 'تعذّر تغيير كلمة المرور'), error: true);
    }
  }

  Future<void> _toggleActive(BuildContext context, WidgetRef ref, Profile m) async {
    final disabling = m.isActive;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(disabling
            ? 'إيقاف حساب ${m.displayName}؟ لن يستطيع الدخول حتى تعيد تفعيله.'
            : 'إعادة تفعيل حساب ${m.displayName}؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(90, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(disabling ? 'إيقاف' : 'تفعيل'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(repoProvider).teamAdmin({'action': 'set_active', 'user_id': m.id, 'active': !disabling});
      ref.invalidate(teamProvider);
      if (context.mounted) showMessage(context, disabling ? 'تم إيقاف الحساب' : 'تم تفعيل الحساب');
    } catch (e) {
      if (context.mounted) showMessage(context, _errorText(e, 'تعذّر تنفيذ الإجراء'), error: true);
    }
  }
}

class _PermissionCard extends ConsumerWidget {
  const _PermissionCard({required this.member, required this.module, required this.editable});
  final Profile member;
  final PermModule module;
  final bool editable;

  Future<void> _set(BuildContext context, WidgetRef ref, String key, bool value) async {
    final m = member;
    final overrides = <String, bool>{
      for (final e in m.permissions.entries)
        if (e.value is bool) e.key: e.value as bool,
    };
    if (value == Perm.roleDefault(m.role, key)) {
      overrides.remove(key);
    } else {
      overrides[key] = value;
    }
    // لا معنى للإضافة أو التعديل بلا عرض
    if (!value && key.endsWith('.view')) {
      for (final i in module.items.where((i) => i.action != 'view')) {
        final k = module.keyOf(i.action);
        if (Perm.roleDefault(m.role, k)) {
          overrides[k] = false;
        } else {
          overrides.remove(k);
        }
      }
    }
    try {
      await ref.read(repoProvider).setMemberPermissions(m.id, overrides);
      ref.invalidate(teamProvider);
    } catch (e) {
      if (context.mounted) showMessage(context, _errorText(e, 'تعذّر حفظ الصلاحية'), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final m = member;
    final custom = module.items.any((i) => m.isCustomized(module.keyOf(i.action)));
    final canView = m.can(module.keyOf('view'));
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(module.label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
          if (custom) StatusChip(label: 'مخصص', bg: p.warnBg, fg: p.warnFg),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final item in module.items)
            () {
              final key = module.keyOf(item.action);
              final on = m.can(key);
              final disabled = !editable || (item.action != 'view' && !canView);
              return Tooltip(
                message: item.note,
                child: FilterChip(
                  label: Text(item.label),
                  selected: on,
                  showCheckmark: true,
                  checkmarkColor: p.primary,
                  selectedColor: p.avatarBg,
                  backgroundColor: p.surface,
                  side: m.isCustomized(key) ? BorderSide(color: p.accent, width: 1.5) : BorderSide(color: p.border),
                  labelStyle: TextStyle(fontWeight: FontWeight.w600, color: on ? p.primary : p.neutralFg),
                  onSelected: disabled ? null : (v) => _set(context, ref, key, v),
                ),
              );
            }(),
        ]),
        const SizedBox(height: 6),
        InkWell(
          onTap: () => showModalBottomSheet<void>(
            context: context,
            builder: (_) => SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(module.label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  for (final i in module.items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(i.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(i.note, style: TextStyle(fontSize: 12, color: p.muted)),
                      ]),
                    ),
                ]),
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text('ماذا تعني كل صلاحية؟',
                style: TextStyle(fontSize: 12, color: p.accentText, fontWeight: FontWeight.w600)),
          ),
        ),
      ]),
    );
  }
}

class _EditMemberSheet extends ConsumerStatefulWidget {
  const _EditMemberSheet(this.m);
  final Profile m;

  @override
  ConsumerState<_EditMemberSheet> createState() => _EditMemberSheetState();
}

class _EditMemberSheetState extends ConsumerState<_EditMemberSheet> {
  late final _name = TextEditingController(text: widget.m.fullName ?? '');
  late final _job = TextEditingController(text: widget.m.jobTitle ?? '');
  late final _phone = TextEditingController(text: widget.m.phone ?? '');
  late final _email = TextEditingController(text: widget.m.email ?? '');
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _job.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) return;
    final email = _email.text.trim().toLowerCase();
    setState(() => _busy = true);
    try {
      await ref.read(repoProvider).teamAdmin({
        'action': 'update',
        'user_id': widget.m.id,
        'name': _name.text.trim(),
        'job_title': _job.text.trim(),
        'phone': _phone.text.trim(),
        if (email.isNotEmpty && email != (widget.m.email ?? '')) 'email': email,
      });
      ref.invalidate(teamProvider);
      ref.invalidate(profileProvider);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showMessage(context, _errorText(e, 'تعذّر الحفظ'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            const Text('تعديل البيانات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'الاسم')),
            const SizedBox(height: 10),
            TextField(controller: _job, decoration: const InputDecoration(labelText: 'المسمى الوظيفي')),
            const SizedBox(height: 10),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'الجوال'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'البريد الإلكتروني (للدخول)'),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'جارٍ الحفظ…' : 'حفظ')),
          ],
        ),
      ),
    );
  }
}
