import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/common.dart';
import '../contribution/proof.dart';
import 'agreement_pdf.dart';

/// بطاقة الاتفاقية في صفحة المساهمة:
/// ١) تنزيل الاتفاقية للتوقيع  ٢) إرفاق الموقعة  ٣) الاعتماد أو الإرجاع للتصحيح
class AgreementCard extends ConsumerStatefulWidget {
  const AgreementCard(this.c, {super.key});
  final Contribution c;

  @override
  ConsumerState<AgreementCard> createState() => _AgreementCardState();
}

class _AgreementCardState extends ConsumerState<AgreementCard> {
  bool _busy = false;

  Future<void> _download() async {
    setState(() => _busy = true);
    try {
      final repo = ref.read(repoProvider);
      final c = widget.c;
      final results = await Future.wait<Object?>([
        repo.agreementTemplate(),
        ref.read(canProvider(Perm.investorsView)) ? repo.investor(c.investorId) : repo.myInvestor(),
        repo.schedule(c.id),
      ]);
      final bytes = await buildAgreementPdf(
        template: results[0] as AgreementTemplate,
        contribution: c,
        investor: results[1] as Investor?,
        schedule: results[2] as List<ScheduleItem>,
      );
      await Printing.sharePdf(bytes: bytes, filename: 'agreement-${c.id.substring(0, 8)}.pdf');
    } catch (_) {
      if (mounted) showMessage(context, 'تعذّر إنشاء الاتفاقية', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _upload() async {
    final picked = await pickProof(context);
    if (picked == null) return;
    setState(() => _busy = true);
    try {
      await ref.read(repoProvider).uploadAgreement(
            contributionId: widget.c.id,
            bytes: picked.bytes,
            fileName: picked.name,
          );
      refreshAll(ref);
      if (mounted) showMessage(context, 'تم إرفاق الاتفاقية الموقعة');
    } catch (_) {
      if (mounted) showMessage(context, 'تعذّر رفع الملف', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openSigned() async {
    try {
      final url = await ref.read(repoProvider).agreementUrl(widget.c.agreementPath!);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) showMessage(context, 'تعذّر فتح الملف', error: true);
    }
  }

  Future<void> _approve() async {
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('اعتماد المساهمة'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('بعد الاعتماد تصبح المساهمة نشطة، ويبدأ جدول الدفعات والتنبيهات، ويُبلَّغ المساهم.',
              style: TextStyle(color: context.palette.muted)),
          const SizedBox(height: 12),
          TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('اعتماد'),
          ),
        ],
      ),
    );
    final text = note.text;
    note.dispose();
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(repoProvider).approveContribution(widget.c.id, note: text);
      refreshAll(ref);
      if (mounted) showMessage(context, 'تم اعتماد المساهمة وأصبحت نشطة');
    } catch (e) {
      final msg = e.toString().contains('no_agreement') ? 'أرفق الاتفاقية الموقعة أولاً' : 'تعذّر الاعتماد';
      if (mounted) showMessage(context, msg, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _return() async {
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إرجاع للتصحيح'),
        content: TextField(
          controller: note,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'ما المطلوب تصحيحه؟'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إرجاع'),
          ),
        ],
      ),
    );
    final text = note.text.trim();
    note.dispose();
    if (ok != true || text.isEmpty) return;
    try {
      await ref.read(repoProvider).returnContribution(widget.c.id, text);
      refreshAll(ref);
      if (mounted) showMessage(context, 'أُعيدت المساهمة مع ملاحظتك');
    } catch (_) {
      if (mounted) showMessage(context, 'تعذّر الإرجاع', error: true);
    }
  }

  Widget _step(int n, String title, {required bool done, Widget? trailing, String? sub}) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: done ? p.okBg : p.neutralBg, shape: BoxShape.circle),
          child: done
              ? Icon(Icons.check, size: 16, color: p.okFg)
              : Text('$n', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.neutralFg)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
            if (sub != null) Text(sub, style: TextStyle(fontSize: 12, color: p.muted)),
          ]),
        ),
        if (trailing != null) trailing,
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = widget.c;
    final canAttach = ref.watch(canProvider(Perm.contributionsAdd)) || ref.watch(canProvider(Perm.contributionsEdit));
    final canApprove = ref.watch(canProvider(Perm.contributionsApprove));
    final attached = c.agreementPath != null;

    if (!c.isPending) {
      return Panel(
        child: Row(children: [
          Icon(Icons.verified_outlined, color: p.success),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('الاتفاقية', style: TextStyle(fontWeight: FontWeight.w700)),
              Text(
                c.approvedAt != null ? 'معتمدة في ${date(c.approvedAt!)}' : 'مساهمة قائمة قبل نظام الاعتماد',
                style: TextStyle(fontSize: 12, color: p.muted),
              ),
            ]),
          ),
          if (attached) TextButton(onPressed: _openSigned, child: const Text('الموقعة')),
          TextButton(onPressed: _busy ? null : _download, child: const Text('تنزيل')),
        ]),
      );
    }

    return Panel(
      color: p.soonBg,
      borderColor: p.soonBg,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.hourglass_top_rounded, color: p.soonFg),
          const SizedBox(width: 8),
          Expanded(
            child: Text('بانتظار الاعتماد',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: p.soonFg)),
          ),
        ]),
        const SizedBox(height: 4),
        Text('لا تصبح المساهمة نشطة ولا تُسجَّل عليها دفعات حتى تُرفق الاتفاقية الموقعة وتُعتمد.',
            style: TextStyle(fontSize: 12, color: p.soonFg)),
        if (c.approvalNote != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(10)),
            child: Text('ملاحظة المعتمِد: ${c.approvalNote}', style: TextStyle(fontSize: 12.5, color: p.dangerFg)),
          ),
        ],
        const SizedBox(height: 6),
        _step(1, 'تنزيل الاتفاقية وتوقيعها',
            done: attached,
            trailing: TextButton(onPressed: _busy ? null : _download, child: const Text('تنزيل PDF'))),
        _step(2, attached ? 'الاتفاقية الموقعة مرفقة' : 'إرفاق الاتفاقية الموقعة',
            done: attached,
            sub: attached ? 'صورة أو PDF' : null,
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (attached) TextButton(onPressed: _openSigned, child: const Text('عرض')),
              if (canAttach)
                TextButton(
                  onPressed: _busy ? null : _upload,
                  child: Text(attached ? 'استبدال' : 'إرفاق'),
                ),
            ])),
        _step(3, 'اعتماد المالك أو المدير المختص', done: false),
        if (canApprove) ...[
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy || !attached ? null : _approve,
                icon: const Icon(Icons.verified_outlined),
                label: const Text('اعتماد'),
              ),
            ),
            const SizedBox(width: 10),
            OutlinedButton(onPressed: _busy ? null : _return, child: const Text('إرجاع للتصحيح')),
          ]),
          if (!attached)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('الاعتماد متاح بعد إرفاق الاتفاقية الموقعة.', style: TextStyle(fontSize: 12, color: p.soonFg)),
            ),
        ],
        const SizedBox(height: 4),
      ]),
    );
  }
}
