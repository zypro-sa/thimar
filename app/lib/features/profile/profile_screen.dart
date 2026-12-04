import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme.dart';
import '../../data/providers.dart';
import '../../widgets/common.dart';

/// الملف الشخصي: كل مستخدم يعدّل اسمه وجواله ومسماه وبريد الدخول.
/// المساهم يغيّر بريده فقط؛ اسمه وجواله تديرهما مؤسسة أفنار من ملفه.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _job = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  bool _loaded = false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _job, _phone, _email]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save({required bool investor, required String originalEmail}) async {
    if (!_form.currentState!.validate()) return;
    final email = _email.text.trim().toLowerCase();
    if (email != originalEmail) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text('سيصبح دخولك إلى التطبيق بالبريد الجديد:\n$email'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(90, 44)),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تأكيد'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(repoProvider).teamAdmin({
        'action': 'update_self',
        if (!investor) 'name': _name.text.trim(),
        if (!investor) 'job_title': _job.text.trim(),
        if (!investor) 'phone': _phone.text.trim(),
        if (email != originalEmail) 'email': email,
      });
      if (email != originalEmail) await Supabase.instance.client.auth.refreshSession();
      ref.invalidate(profileProvider);
      ref.invalidate(teamProvider);
      ref.invalidate(myInvestorProvider);
      if (mounted) showMessage(context, 'تم حفظ بياناتك');
    } catch (e) {
      final s = e.toString();
      final msg = s.contains('email_already_registered')
          ? 'هذا البريد مستخدم في حساب آخر'
          : s.contains('invalid_email')
              ? 'البريد غير صحيح'
              : 'تعذّر الحفظ';
      if (mounted) showMessage(context, msg, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final profile = ref.watch(profileProvider).valueOrNull;
    final investorRecord = ref.watch(myInvestorProvider).valueOrNull;
    if (profile == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    final investor = profile.isInvestor;
    final originalEmail = (profile.email ?? Supabase.instance.client.auth.currentUser?.email ?? '').toLowerCase();
    if (!_loaded) {
      _loaded = true;
      _name.text = investor ? (investorRecord?.fullName ?? profile.fullName ?? '') : (profile.fullName ?? '');
      _job.text = profile.jobTitle ?? '';
      _phone.text = investor ? (investorRecord?.phone ?? '') : (profile.phone ?? '');
      _email.text = originalEmail;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('الملف الشخصي')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Center(child: Avatar(_name.text.isEmpty ? originalEmail : _name.text, size: 72, filled: true)),
              const SizedBox(height: 8),
              Center(
                child: StatusChip(label: profile.roleLabel, bg: p.avatarBg, fg: p.primary),
              ),
              const SizedBox(height: 18),
              Panel(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('البيانات الشخصية', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.primary)),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _name,
                    enabled: !investor,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(labelText: 'الاسم'),
                    validator: (v) => (!investor && (v == null || v.trim().isEmpty)) ? 'الاسم مطلوب' : null,
                  ),
                  const SizedBox(height: 12),
                  if (!investor) ...[
                    TextFormField(controller: _job, decoration: const InputDecoration(labelText: 'المسمى الوظيفي')),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: _phone,
                    enabled: !investor,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'رقم الجوال', hintText: '05xxxxxxxx'),
                  ),
                  const SizedBox(height: 12),
                  if (investor)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text('لتعديل اسمك أو رقم جوالك تواصل مع مؤسسة أفنار.',
                          style: TextStyle(fontSize: 12, color: p.muted)),
                    ),
                ]),
              ),
              const SizedBox(height: 12),
              Panel(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('بيانات الدخول', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.primary)),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'البريد الإلكتروني'),
                    validator: (v) => (v == null || !v.contains('@')) ? 'اكتب بريداً صحيحاً' : null,
                  ),
                  const SizedBox(height: 6),
                  Text('تدخل به إلى التطبيق. تغييره يغيّر بريد الدخول فوراً.',
                      style: TextStyle(fontSize: 12, color: p.muted)),
                ]),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy ? null : () => _save(investor: investor, originalEmail: originalEmail),
                child: Text(_busy ? 'جارٍ الحفظ…' : 'حفظ'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
