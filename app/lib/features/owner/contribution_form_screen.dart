import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/common.dart';

/// مساهمة جديدة: المبلغ والنسبة والتاريخ والمدة، والباقي يُحسب تلقائياً
class ContributionFormScreen extends ConsumerStatefulWidget {
  const ContributionFormScreen({super.key, this.investorId});
  final String? investorId;

  @override
  ConsumerState<ContributionFormScreen> createState() => _ContributionFormScreenState();
}

class _ContributionFormScreenState extends ConsumerState<ContributionFormScreen> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _rate = TextEditingController();
  final _customMonths = TextEditingController();
  final _notes = TextEditingController();
  String? _investorId;
  DateTime _start = DateTime.now();
  int _months = 12;
  bool _custom = false;
  bool _busy = false;

  static const _presets = [6, 12, 18, 24];

  @override
  void initState() {
    super.initState();
    _investorId = widget.investorId;
    for (final c in [_amount, _rate, _customMonths]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_amount, _rate, _customMonths, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  double _parse(String s) => double.tryParse(s.replaceAll(',', '').replaceAll('٫', '.').trim()) ?? 0;
  int get _effectiveMonths => _custom ? (int.tryParse(_customMonths.text.trim()) ?? 0) : _months;

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
      helpText: 'تاريخ المساهمة',
    );
    if (d != null) setState(() => _start = d);
  }

  Future<void> _save() async {
    if (_investorId == null) {
      showMessage(context, 'اختر المساهم أولاً', error: true);
      return;
    }
    if (!_form.currentState!.validate()) return;
    if (_effectiveMonths <= 0) {
      showMessage(context, 'اكتب مدة صحيحة بالأشهر', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final id = await ref.read(repoProvider).addContribution(
            investorId: _investorId!,
            amount: _parse(_amount.text),
            startDate: _start,
            returnRate: _parse(_rate.text),
            durationMonths: _effectiveMonths,
            notes: _notes.text,
          );
      refreshAll(ref);
      if (!mounted) return;
      showMessage(context, 'تم حفظ المساهمة');
      context.pushReplacement('/contributions/$id');
    } catch (_) {
      if (mounted) showMessage(context, 'تعذّر الحفظ، حاول مرة أخرى', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final investors = ref.watch(investorsProvider).valueOrNull ?? const <Investor>[];
    final calc = ContributionCalc(
      amount: _parse(_amount.text),
      rate: _parse(_rate.text),
      start: _start,
      months: _effectiveMonths,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('مساهمة جديدة')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Panel(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('المساهم', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.primary)),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: ValueKey('inv-${investors.length}'),
                    initialValue: investors.any((i) => i.id == _investorId) ? _investorId : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'اختر المساهم'),
                    items: [
                      for (final i in investors) DropdownMenuItem(value: i.id, child: Text(i.fullName)),
                    ],
                    onChanged: (v) => setState(() => _investorId = v),
                    validator: (v) => v == null ? 'اختر المساهم' : null,
                  ),
                  if (ref.watch(canProvider(Perm.investorsAdd)))
                    TextButton.icon(
                    onPressed: () => context.push('/investors/new'),
                    icon: const Icon(Icons.person_add_alt, size: 18),
                    label: const Text('إضافة مساهم جديد'),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              Panel(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('بيانات المساهمة', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.primary)),
                  const SizedBox(height: 12),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      flex: 3,
                      child: TextFormField(
                        controller: _amount,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(labelText: 'مبلغ المساهمة (ر.س)'),
                        validator: (v) => _parse(v ?? '') <= 0 ? 'اكتب المبلغ' : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _rate,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(labelText: 'العائد السنوي %'),
                        validator: (v) {
                          final r = double.tryParse((v ?? '').replaceAll('٫', '.').trim());
                          return (r == null || r < 0) ? 'اكتب النسبة' : null;
                        },
                      ),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: _pickDate,
                    borderRadius: BorderRadius.circular(12),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'تاريخ المساهمة',
                        suffixIcon: Icon(Icons.calendar_month_outlined),
                      ),
                      child: Text(date(_start)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('مدة المساهمة', style: TextStyle(fontSize: 13, color: p.neutralFg)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final m in _presets) _durationChip(months(m), !_custom && _months == m, () {
                      setState(() {
                        _custom = false;
                        _months = m;
                      });
                    }),
                    _durationChip('مدة أخرى', _custom, () => setState(() => _custom = true)),
                  ]),
                  if (_custom) ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _customMonths,
                      keyboardType: TextInputType.number,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(labelText: 'المدة بالأشهر'),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(controller: _notes, maxLines: 2, decoration: const InputDecoration(labelText: 'ملاحظات')),
                ]),
              ),
              const SizedBox(height: 12),
              Panel(
                color: p.warnBg,
                borderColor: p.warnBg,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('يُحسب تلقائياً', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.warnFg)),
                  InfoRow('تاريخ الاستحقاق', _effectiveMonths > 0 ? date(calc.maturity) : '—'),
                  InfoRow('قيمة العائد', '${money(calc.returnAmount)} ر.س'),
                  InfoRow('الإجمالي المستحق', '${money(calc.total)} ر.س', valueColor: p.primary, last: true),
                ]),
              ),
              const SizedBox(height: 20),
              FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'جارٍ الحفظ…' : 'حفظ المساهمة')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _durationChip(String label, bool selected, VoidCallback onTap) {
    final p = context.palette;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onTap(),
      selectedColor: p.hero,
      backgroundColor: p.surface,
      side: BorderSide(color: selected ? p.hero : p.border),
      labelStyle: TextStyle(fontWeight: FontWeight.w600, color: selected ? Colors.white : p.neutralFg),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
  }
}
