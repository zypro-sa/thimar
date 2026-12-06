import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import 'agreement_fill.dart';
import 'agreement_pdf.dart';

/// محرر قالب الاتفاقية: عنوان، مقدمة، بنود، خاتمة.
/// المتغيرات تُدرج بزر {} وتُكتب بالشكل {{اسم_المساهم}}.
class TemplateEditorScreen extends ConsumerWidget {
  const TemplateEditorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tpl = ref.watch(agreementTemplateProvider);
    return asyncView(
      tpl,
      (t) => _Editor(initial: t),
      onRetry: () => ref.invalidate(agreementTemplateProvider),
    );
  }
}

class _ClauseCtl {
  _ClauseCtl(String title, String body)
      : title = TextEditingController(text: title),
        body = TextEditingController(text: body);
  final TextEditingController title, body;
  void dispose() {
    title.dispose();
    body.dispose();
  }
}

class _Editor extends ConsumerStatefulWidget {
  const _Editor({required this.initial});
  final AgreementTemplate initial;

  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  late final _title = TextEditingController(text: widget.initial.title);
  late final _intro = TextEditingController(text: widget.initial.intro ?? '');
  late final _closing = TextEditingController(text: widget.initial.closing ?? '');
  late final List<_ClauseCtl> _clauses = [for (final c in widget.initial.clauses) _ClauseCtl(c.title, c.body)];
  bool _busy = false;
  bool _dirty = false;

  @override
  void dispose() {
    _title.dispose();
    _intro.dispose();
    _closing.dispose();
    for (final c in _clauses) {
      c.dispose();
    }
    super.dispose();
  }

  AgreementTemplate _current() => AgreementTemplate(
        title: _title.text.trim().isEmpty ? 'اتفاقية مساهمة' : _title.text.trim(),
        intro: _intro.text.trim(),
        closing: _closing.text.trim(),
        clauses: [
          for (final c in _clauses)
            if (c.title.text.trim().isNotEmpty || c.body.text.trim().isNotEmpty)
              AgreementClause(c.title.text.trim(), c.body.text.trim()),
        ],
      );

  void _touch() {
    if (!_dirty) setState(() => _dirty = true);
  }

  Future<void> _save() async {
    final t = _current();
    final unknown = unknownVariables([t.title, t.intro, t.closing, ...t.clauses.map((c) => '${c.title} ${c.body}')]
        .join(' '));
    if (unknown.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text('متغيرات غير معروفة لن تُستبدل: ${unknown.map((e) => '{{$e}}').join('، ')}\nهل تحفظ رغم ذلك؟'),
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
    setState(() => _busy = true);
    try {
      await ref.read(repoProvider).saveAgreementTemplate(t);
      ref.invalidate(agreementTemplateProvider);
      if (mounted) {
        setState(() => _dirty = false);
        showMessage(context, 'تم حفظ القالب');
      }
    } catch (_) {
      if (mounted) showMessage(context, 'تعذّر حفظ القالب', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _preview() async {
    try {
      final c = sampleContribution();
      final schedule = ScheduleCalc.build(
        amount: c.amount,
        rate: c.returnRate,
        start: c.startDate,
        months: c.durationMonths,
        frequency: c.paymentFrequency,
        method: c.payoutMethod,
      );
      final bytes = await buildAgreementPdf(
        template: _current(),
        contribution: c,
        investor: Investor(id: 'sample', fullName: 'اسم المساهم', phone: '05xxxxxxxx', bankName: 'البنك', iban: 'SA00 0000 0000 0000 0000 0000'),
        schedule: schedule,
        sample: true,
      );
      await Printing.sharePdf(bytes: bytes, filename: 'agreement-preview.pdf');
    } catch (_) {
      if (mounted) showMessage(context, 'تعذّرت المعاينة', error: true);
    }
  }

  /// يدرج متغيراً في موضع المؤشر
  Future<void> _insertVar(TextEditingController c) async {
    final key = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('إدراج متغير', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('يُستبدل تلقائياً ببيانات كل مساهمة', style: TextStyle(fontSize: 12, color: context.palette.muted)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in agreementVariables.entries)
                ActionChip(label: Text(e.value), onPressed: () => Navigator.pop(ctx, e.key)),
            ]),
          ]),
        ),
      ),
    );
    if (key == null) return;
    final text = '{{$key}}';
    final sel = c.selection;
    final start = sel.isValid ? sel.start : c.text.length;
    final end = sel.isValid ? sel.end : c.text.length;
    c.value = TextEditingValue(
      text: c.text.replaceRange(start, end, text),
      selection: TextSelection.collapsed(offset: start + text.length),
    );
    _touch();
  }

  Widget _field(TextEditingController c, String label, {int lines = 1, bool vars = true}) => TextField(
        controller: c,
        minLines: lines,
        maxLines: lines == 1 ? 1 : 12,
        onChanged: (_) => _touch(),
        decoration: InputDecoration(
          labelText: label,
          alignLabelWithHint: lines > 1,
          suffixIcon: vars
              ? IconButton(
                  tooltip: 'إدراج متغير',
                  icon: const Icon(Icons.data_object),
                  onPressed: () => _insertVar(c),
                )
              : null,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(
        title: const Text('قالب الاتفاقية'),
        actions: [
          IconButton(tooltip: 'معاينة PDF', icon: const Icon(Icons.picture_as_pdf_outlined), onPressed: _preview),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
          decoration: BoxDecoration(color: p.surface, border: Border(top: BorderSide(color: p.border))),
          child: FilledButton(
            onPressed: _busy || !_dirty ? null : _save,
            child: Text(_busy ? 'جارٍ الحفظ…' : (_dirty ? 'حفظ القالب' : 'محفوظ')),
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Panel(
              color: p.avatarBg,
              borderColor: p.avatarBg,
              child: Text(
                'البنود الثابتة تكتبها كما هي. لإضافة بيانات تتغير مع كل مساهمة اضغط زر {} داخل الحقل '
                'واختر المتغير، مثل اسم المساهم أو المبلغ. القالب يُطبّق على الاتفاقيات الجديدة، '
                'ويُستحسن مراجعته مع مستشار قانوني.',
                style: TextStyle(fontSize: 12.5, height: 1.6, color: p.primary),
              ),
            ),
            const SizedBox(height: 14),
            _field(_title, 'عنوان الاتفاقية', vars: false),
            const SizedBox(height: 12),
            _field(_intro, 'المقدمة (الأطراف)', lines: 3),
            const SizedBox(height: 18),
            Row(children: [
              const Expanded(child: SectionHeader('البنود')),
              Text('${_clauses.length}', style: TextStyle(color: p.muted)),
            ]),
            const SizedBox(height: 6),
            for (var i = 0; i < _clauses.length; i++) ...[
              Panel(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Text(clauseOrdinal(i), style: TextStyle(fontWeight: FontWeight.w700, color: p.primary)),
                    const Spacer(),
                    IconButton(
                      tooltip: 'تحريك للأعلى',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.arrow_upward, size: 20),
                      onPressed: i == 0
                          ? null
                          : () => setState(() {
                                _clauses.insert(i - 1, _clauses.removeAt(i));
                                _dirty = true;
                              }),
                    ),
                    IconButton(
                      tooltip: 'تحريك للأسفل',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.arrow_downward, size: 20),
                      onPressed: i == _clauses.length - 1
                          ? null
                          : () => setState(() {
                                _clauses.insert(i + 1, _clauses.removeAt(i));
                                _dirty = true;
                              }),
                    ),
                    IconButton(
                      tooltip: 'حذف البند',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.delete_outline, size: 20, color: p.dangerFg),
                      onPressed: () => setState(() {
                        _clauses.removeAt(i).dispose();
                        _dirty = true;
                      }),
                    ),
                  ]),
                  _field(_clauses[i].title, 'عنوان البند', vars: false),
                  const SizedBox(height: 10),
                  _field(_clauses[i].body, 'نص البند', lines: 3),
                ]),
              ),
              const SizedBox(height: 10),
            ],
            OutlinedButton.icon(
              onPressed: () => setState(() {
                _clauses.add(_ClauseCtl('', ''));
                _dirty = true;
              }),
              icon: const Icon(Icons.add),
              label: const Text('إضافة بند'),
            ),
            const SizedBox(height: 18),
            _field(_closing, 'الخاتمة', lines: 2),
            const SizedBox(height: 12),
            Text('التواقيع وجدول الدفعات يُضافان تلقائياً في آخر الاتفاقية. آخر تحديث للمعاينة: ${date(DateTime.now())}',
                style: TextStyle(fontSize: 11.5, color: p.muted)),
          ],
        ),
      ),
    );
  }
}
