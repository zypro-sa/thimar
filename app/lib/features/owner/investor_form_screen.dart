import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/common.dart';

/// إضافة مساهم أو تعديل بياناته
class InvestorFormScreen extends ConsumerStatefulWidget {
  const InvestorFormScreen({super.key, this.investorId});
  final String? investorId;

  @override
  ConsumerState<InvestorFormScreen> createState() => _InvestorFormScreenState();
}

class _InvestorFormScreenState extends ConsumerState<InvestorFormScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _bank = TextEditingController();
  final _iban = TextEditingController();
  final _nationality = TextEditingController();
  final _residence = TextEditingController();
  final _nationalId = TextEditingController();
  final _notes = TextEditingController();
  bool _busy = false;
  bool _loaded = false;

  bool get _editing => widget.investorId != null;

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _bank, _iban, _notes, _nationality, _residence, _nationalId]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(Investor i) {
    if (_loaded) return;
    _loaded = true;
    _name.text = i.fullName;
    _phone.text = i.phone ?? '';
    _email.text = i.email ?? '';
    _bank.text = i.bankName ?? '';
    _iban.text = i.iban ?? '';
    _nationality.text = i.nationality ?? '';
    _residence.text = i.residence ?? '';
    _nationalId.text = i.nationalId ?? '';
    _notes.text = i.notes ?? '';
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final id = await ref.read(repoProvider).saveInvestor(
            id: widget.investorId,
            fullName: _name.text,
            phone: _phone.text,
            email: _email.text,
            bankName: _bank.text,
            iban: _iban.text,
            nationality: _nationality.text,
            residence: _residence.text,
            nationalId: _nationalId.text,
            notes: _notes.text,
          );
      refreshAll(ref);
      if (!mounted) return;
      showMessage(context, _editing ? 'تم حفظ التعديلات' : 'تمت إضافة المساهم');
      if (_editing) {
        context.pop();
      } else {
        context.pushReplacement('/investors/$id');
      }
    } catch (e) {
      if (!mounted) return;
      final dup = e.toString().contains('duplicate');
      showMessage(context, dup ? 'هذا البريد مرتبط بمساهم آخر' : 'تعذّر الحفظ، حاول مرة أخرى', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (_editing) {
      final inv = ref.watch(investorProvider(widget.investorId!));
      inv.whenData(_fill);
      if (!_loaded) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
    }

    Widget field(TextEditingController c, String label,
            {TextInputType? type, bool ltr = false, String? Function(String?)? validator, int lines = 1, String? hint}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextFormField(
            controller: c,
            keyboardType: type,
            textDirection: ltr ? TextDirection.ltr : null,
            maxLines: lines,
            validator: validator,
            decoration: InputDecoration(labelText: label, hintText: hint),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: Text(_editing ? 'تعديل بيانات المساهم' : 'مساهم جديد')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Panel(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('بيانات المساهم', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.primary)),
                  const SizedBox(height: 12),
                  field(_name, 'الاسم الكامل',
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'الاسم مطلوب' : null),
                  field(_phone, 'رقم الجوال', type: TextInputType.phone, ltr: true, hint: '05xxxxxxxx'),
                  field(_email, 'البريد الإلكتروني', type: TextInputType.emailAddress, ltr: true,
                      hint: 'يُستخدم لدخول المساهم إلى التطبيق',
                      validator: (v) => (v != null && v.trim().isNotEmpty && !v.contains('@')) ? 'بريد غير صحيح' : null),
                ]),
              ),
              const SizedBox(height: 12),
              Panel(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('بيانات الهوية (تظهر في الاتفاقية)',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.primary)),
                  const SizedBox(height: 12),
                  field(_nationality, 'الجنسية', hint: 'سعودي'),
                  field(_residence, 'مكان الإقامة', hint: 'محافظة الجبيل، المنطقة الشرقية'),
                  field(_nationalId, 'رقم الهوية / الإقامة', type: TextInputType.number, ltr: true, hint: '10 أرقام',
                      validator: (v) {
                        final t = (v ?? '').replaceAll(' ', '');
                        return t.isEmpty || RegExp(r'^[0-9]{10}$').hasMatch(t) ? null : 'رقم الهوية 10 أرقام';
                      }),
                ]),
              ),
              const SizedBox(height: 12),
              Panel(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('الحساب البنكي لاستلام المبالغ',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.primary)),
                  const SizedBox(height: 12),
                  field(_bank, 'اسم البنك'),
                  field(_iban, 'رقم الآيبان', ltr: true, hint: 'SA00 0000 0000 0000 0000 0000'),
                  field(_notes, 'ملاحظات', lines: 3),
                ]),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: Text(_busy ? 'جارٍ الحفظ…' : 'حفظ'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
