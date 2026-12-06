import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/common.dart';
import '../contribution/schedule_widgets.dart';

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

  // جدول الدفعات
  String _frequency = 'maturity';
  String _method = 'periodic_return';
  DateTime? _firstDue;
  final List<_Row> _rows = [];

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
    for (final r in _rows) {
      r.amount.dispose();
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
    if (_frequency == 'custom') {
      final items = _customItems();
      final total = ContributionCalc(
              amount: _parse(_amount.text), rate: _parse(_rate.text), start: _start, months: _effectiveMonths)
          .total;
      final sum = items.fold<double>(0, (a, b) => a + b.amount);
      if (items.isEmpty) {
        showMessage(context, 'أضف دفعة واحدة على الأقل للجدول اليدوي', error: true);
        return;
      }
      if ((sum - total).abs() > 0.01) {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            content: Text('مجموع الجدول (${money(sum)}) لا يساوي الإجمالي المستحق (${money(total)}). هل تحفظ رغم ذلك؟'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تعديل')),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(90, 44)),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('حفظ'),
              ),
            ],
          ),
        );
        if (ok != true) return;
      }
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
            frequency: _frequency,
            method: _method,
            firstDueDate: _frequency == 'maturity' || _frequency == 'custom' ? null : _firstDue,
            customSchedule: _frequency == 'custom' ? _customItems() : null,
          );
      refreshAll(ref);
      if (!mounted) return;
      showMessage(context, 'تم الحفظ. المساهمة بانتظار إرفاق الاتفاقية واعتمادها');
      context.pushReplacement('/contributions/$id');
    } catch (_) {
      if (mounted) showMessage(context, 'تعذّر الحفظ، حاول مرة أخرى', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<ScheduleItem> _customItems() => [
        for (final r in _rows)
          if (_parse(r.amount.text) > 0) ScheduleItem(seq: 0, dueDate: r.date, amount: _parse(r.amount.text)),
      ];

  void _addRow() {
    final last = _rows.isEmpty ? _start : _rows.last.date;
    setState(() => _rows.add(_Row(addMonths(last, 1))..amount.addListener(() => setState(() {}))));
  }

  Future<void> _pickFirstDue() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _firstDue ?? addMonths(_start, 1),
      firstDate: _start,
      lastDate: DateTime(2100),
      helpText: 'تاريخ أول دفعة',
    );
    if (d != null) setState(() => _firstDue = d);
  }

  Widget _scheduleSection(ContributionCalc calc) {
    final p = context.palette;
    final periodic = _frequency != 'maturity' && _frequency != 'custom';
    final preview = _frequency == 'custom'
        ? [
            for (var i = 0; i < _customItems().length; i++)
              ScheduleItem(seq: i + 1, dueDate: _customItems()[i].dueDate, amount: _customItems()[i].amount),
          ]
        : ScheduleCalc.build(
            amount: calc.amount,
            rate: calc.rate,
            start: _start,
            months: _effectiveMonths,
            frequency: _frequency,
            method: _method,
            firstDue: periodic ? _firstDue : null,
          );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('جدول الدفعات', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.primary)),
          const SizedBox(height: 4),
          Text('متى يستلم المساهم مستحقاته حتى تاريخ الاستحقاق', style: TextStyle(fontSize: 12, color: p.muted)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in Contribution.frequencies.entries)
              _durationChip(e.key == 'maturity' ? 'عند الاستحقاق' : e.value, _frequency == e.key, () {
                setState(() {
                  _frequency = e.key;
                  if (e.key == 'custom' && _rows.isEmpty) _addRow();
                });
              }),
          ]),
          if (periodic) ...[
            const SizedBox(height: 14),
            Text('طريقة الدفع', style: TextStyle(fontSize: 13, color: p.neutralFg)),
            const SizedBox(height: 8),
            for (final e in Contribution.methods.entries) ...[
              Panel(
                onTap: () => setState(() => _method = e.key),
                color: _method == e.key ? p.avatarBg : null,
                borderColor: _method == e.key ? p.primary : null,
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Icon(_method == e.key ? Icons.radio_button_checked : Icons.radio_button_off,
                      color: _method == e.key ? p.primary : p.muted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(e.value, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(
                        e.key == 'equal'
                            ? 'رأس المال والعائد مقسومان بالتساوي على كل الدفعات'
                            : 'يستلم العائد على دفعات، ويعود رأس المال كاملاً مع آخر دفعة',
                        style: TextStyle(fontSize: 12, color: p.muted),
                      ),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 8),
            ],
            InkWell(
              onTap: _pickFirstDue,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: 'تاريخ أول دفعة',
                  helperText: _firstDue == null ? 'افتراضياً بعد فترة واحدة من تاريخ المساهمة' : null,
                  suffixIcon: _firstDue == null
                      ? const Icon(Icons.calendar_month_outlined)
                      : IconButton(
                          tooltip: 'إرجاع للافتراضي',
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() => _firstDue = null),
                        ),
                ),
                child: Text(date(_firstDue ?? (preview.isNotEmpty ? preview.first.dueDate : _start))),
              ),
            ),
          ],
          if (_frequency == 'custom') ...[
            const SizedBox(height: 12),
            for (var i = 0; i < _rows.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  SizedBox(width: 22, child: Text('${i + 1}', style: TextStyle(color: p.muted))),
                  Expanded(
                    flex: 5,
                    child: InkWell(
                      onTap: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: _rows[i].date,
                          firstDate: DateTime(2015),
                          lastDate: DateTime(2100),
                        );
                        if (d != null) setState(() => _rows[i].date = d);
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(labelText: 'التاريخ', isDense: true),
                        child: Text(date(_rows[i].date)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 5,
                    child: TextField(
                      controller: _rows[i].amount,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(labelText: 'المبلغ', isDense: true),
                    ),
                  ),
                  IconButton(
                    tooltip: 'حذف',
                    icon: Icon(Icons.remove_circle_outline, color: p.dangerFg),
                    onPressed: () => setState(() => _rows.removeAt(i).amount.dispose()),
                  ),
                ]),
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(onPressed: _addRow, icon: const Icon(Icons.add), label: const Text('إضافة دفعة')),
            ),
            () {
              final sum = _customItems().fold<double>(0, (a, b) => a + b.amount);
              final diff = calc.total - sum;
              return Text(
                diff.abs() < 0.01
                    ? 'المجموع يطابق الإجمالي المستحق ✓'
                    : 'المجموع ${money(sum)} · ${diff > 0 ? 'ناقص' : 'زائد'} ${money(diff.abs())} عن الإجمالي',
                style: TextStyle(fontSize: 12, color: diff.abs() < 0.01 ? p.success : p.warnFg),
              );
            }(),
          ],
        ]),
      ),
      if (preview.length > 1 || _frequency != 'maturity') ...[
        const SizedBox(height: 10),
        ScheduleTable(preview, preview: true, maxRows: 6),
      ],
    ]);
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
              _scheduleSection(calc),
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

class _Row {
  _Row(this.date);
  DateTime date;
  final TextEditingController amount = TextEditingController();
}
