import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/common.dart';
import 'proof.dart';

Future<void> showPaymentSheet(BuildContext context, Contribution c) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: _PaymentSheet(c),
      ),
    );

/// تسجيل دفعة: عائد، سداد جزئي، سداد نهائي، أو قيد تصحيح بمبلغ سالب
class _PaymentSheet extends ConsumerStatefulWidget {
  const _PaymentSheet(this.c);
  final Contribution c;

  @override
  ConsumerState<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends ConsumerState<_PaymentSheet> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _reference = TextEditingController();
  final _notes = TextEditingController();
  String _kind = 'return';
  String _method = 'bank_transfer';
  DateTime _date = DateTime.now();
  bool _busy = false;
  PickedProof? _proof;

  @override
  void initState() {
    super.initState();
    // اقتراح مبلغ القسط القادم
    if (widget.c.dueAmount > 0) _amount.text = widget.c.dueAmount.toStringAsFixed(2);
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    _notes.dispose();
    super.dispose();
  }

  double get _value => double.tryParse(_amount.text.replaceAll(',', '').replaceAll('٫', '.').trim()) ?? 0;

  void _setKind(String k) {
    setState(() {
      _kind = k;
      if (k == 'final') _amount.text = widget.c.remaining > 0 ? widget.c.remaining.toStringAsFixed(2) : '';
    });
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2015),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (d != null) setState(() => _date = d);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final amount = _kind == 'reversal' ? -_value.abs() : _value;
    setState(() => _busy = true);
    try {
      String? receiptPath;
      if (_proof != null) {
        receiptPath = await ref.read(repoProvider).uploadProof(
              contributionId: widget.c.id,
              bytes: _proof!.bytes,
              fileName: _proof!.name,
            );
      }
      await ref.read(repoProvider).addPayment(
            contributionId: widget.c.id,
            amount: amount,
            paidOn: _date,
            kind: _kind,
            method: _method,
            reference: _reference.text,
            notes: _notes.text,
            receiptPath: receiptPath,
          );
      if (_kind == 'final' || widget.c.remaining - amount <= 0) {
        await ref.read(repoProvider).setContributionStatus(widget.c.id, 'completed');
      }
      refreshAll(ref);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(const SnackBar(content: Text('تم تسجيل الدفعة')));
    } catch (_) {
      if (mounted) showMessage(context, 'تعذّر تسجيل الدفعة', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final over = _kind != 'reversal' && _value > widget.c.remaining + 0.001;
    return SafeArea(
      child: Form(
        key: _form,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            const Text('تسجيل دفعة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            Text('المتبقي على هذه المساهمة ${money(widget.c.remaining)} ر.س',
                style: TextStyle(fontSize: 13, color: p.muted)),
            if (widget.c.hasSchedule)
              Text('القسط المستحق: ${money(widget.c.dueAmount)} ر.س · ${date(widget.c.dueDate)}',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.primary)),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in Payment.kinds.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: _kind == e.key,
                  showCheckmark: false,
                  onSelected: (_) => _setKind(e.key),
                  selectedColor: p.hero,
                  backgroundColor: p.surface,
                  side: BorderSide(color: _kind == e.key ? p.hero : p.border),
                  labelStyle:
                      TextStyle(fontWeight: FontWeight.w600, color: _kind == e.key ? Colors.white : p.neutralFg),
                ),
            ]),
            if (_kind == 'reversal')
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('قيد التصحيح يُلغي أثر دفعة سُجّلت بالخطأ، ويُخصم من «حصل».',
                    style: TextStyle(fontSize: 12, color: p.muted)),
              ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _amount,
              onChanged: (_) => setState(() {}),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: 'المبلغ (ر.س)',
                helperText: over ? 'المبلغ أكبر من المتبقي' : null,
                helperStyle: TextStyle(color: p.warnFg),
              ),
              validator: (_) => _value <= 0 ? 'اكتب المبلغ' : null,
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: InkWell(
                  onTap: _pickDate,
                  borderRadius: BorderRadius.circular(12),
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: 'التاريخ'),
                    child: Text(date(_date)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _method,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'الطريقة'),
                  items: [
                    for (final e in Payment.methods.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  onChanged: (v) => setState(() => _method = v ?? 'bank_transfer'),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            TextFormField(
              controller: _reference,
              decoration: const InputDecoration(labelText: 'رقم الحوالة أو المرجع (اختياري)'),
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _notes, decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)')),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () async {
                      final f = await pickProof(context);
                      if (f != null) setState(() => _proof = f);
                    },
              icon: Icon(_proof == null ? Icons.attach_file : Icons.check_circle_outline,
                  color: _proof == null ? null : p.success),
              label: Text(
                _proof == null ? 'إرفاق إثبات السداد (اختياري)' : _proof!.name,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (_proof != null)
              TextButton(onPressed: () => setState(() => _proof = null), child: const Text('إزالة الملف')),
            const SizedBox(height: 18),
            FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'جارٍ الحفظ…' : 'حفظ الدفعة')),
          ],
        ),
      ),
    );
  }
}
