import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/logo.dart';

/// الدخول بالبريد وكلمة المرور فقط؛ لا يوجد إنشاء حساب، فالمالك هو من يضيف المساهمين.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hide = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: _email.text.trim().toLowerCase(),
        password: _password.text,
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      final msg = e.message.toLowerCase().contains('invalid')
          ? 'البريد أو كلمة المرور غير صحيحة'
          : 'تعذّر تسجيل الدخول، حاول مرة أخرى';
      showMessage(context, msg, error: true);
    } catch (_) {
      if (mounted) showMessage(context, 'تحقق من اتصالك بالإنترنت', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    final email = _email.text.trim().toLowerCase();
    if (!email.contains('@')) {
      showMessage(context, 'اكتب بريدك أولاً ثم اضغط «نسيت كلمة المرور»');
      return;
    }
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(email);
      if (mounted) showMessage(context, 'إن كان البريد مسجلاً فستصلك رسالة لإعادة تعيين كلمة المرور');
    } catch (_) {
      if (mounted) showMessage(context, 'تعذّر الإرسال، تواصل مع المالك', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: AfnaarMark(width: 120)),
                    const SizedBox(height: 16),
                    const Text('ثمار',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
                    Text('من أفنار', textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                    const SizedBox(height: 32),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(labelText: 'البريد الإلكتروني'),
                      validator: (v) => (v == null || !v.contains('@')) ? 'اكتب بريداً صحيحاً' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _password,
                      obscureText: _hide,
                      textDirection: TextDirection.ltr,
                      autofillHints: const [AutofillHints.password],
                      onFieldSubmitted: (_) => _signIn(),
                      decoration: InputDecoration(
                        labelText: 'كلمة المرور',
                        suffixIcon: IconButton(
                          tooltip: _hide ? 'إظهار' : 'إخفاء',
                          icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                          onPressed: () => setState(() => _hide = !_hide),
                        ),
                      ),
                      validator: (v) => (v == null || v.isEmpty) ? 'اكتب كلمة المرور' : null,
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _busy ? null : _signIn,
                      child: _busy
                          ? const SizedBox(
                              width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                          : const Text('دخول'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(onPressed: _forgot, child: const Text('نسيت كلمة المرور')),
                    const SizedBox(height: 16),
                    Text(
                      'الدخول متاح للمساهمين المسجلين فقط. للحصول على حساب تواصل مع مؤسسة أفنار.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: p.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
