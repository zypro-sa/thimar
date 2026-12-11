import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
import 'contract_snapshot.dart';

/// بطاقة الاتفاقية في صفحة المساهمة:
/// إما توقيع إلكتروني (إرسال للتوقيع ← توقيع الطرفين) أو تنزيل وإرفاق نسخة موقعة يدوياً،
/// ثم الاعتماد أو الإرجاع للتصحيح.
class AgreementCard extends ConsumerStatefulWidget {
  const AgreementCard(this.c, {super.key});
  final Contribution c;

  @override
  ConsumerState<AgreementCard> createState() => _AgreementCardState();
}

class _AgreementCardState extends ConsumerState<AgreementCard> {
  bool _busy = false;

  /// بيانات العقد من القالب الحالي (قبل الإرسال للتوقيع)
  Future<ContractSnapshot> _freshSnapshot() async {
    final repo = ref.read(repoProvider);
    final c = widget.c;
    final results = await Future.wait<Object?>([
      repo.agreementTemplate(),
      ref.read(canProvider(Perm.investorsView)) ? repo.investor(c.investorId) : repo.myInvestor(),
      repo.schedule(c.id),
    ]);
    return ContractSnapshot.fromTemplate(
      results[0] as AgreementTemplate,
      c,
      results[1] as Investor?,
      results[2] as List<ScheduleItem>,
    );
  }

  Future<void> _download() async {
    setState(() => _busy = true);
    try {
      final c = widget.c;
      final bytes = c.isSentForSigning
          ? await buildContractPdf(
              ContractSnapshot.fromMap(c.contractSnapshot!),
              signatures: await ref.read(repoProvider).signatures(c.id),
            )
          : await buildContractPdf(await _freshSnapshot());
      await Printing.sharePdf(bytes: bytes, filename: 'contract-${c.contractRef}.pdf');
    } catch (_) {
      if (mounted) showMessage(context, 'تعذّر إنشاء العقد', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendForSigning() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إرسال للتوقيع الإلكتروني'),
        content: Text(
          'يُجمَّد نص العقد بالقالب والبيانات الحالية، ويصل للمساهم إشعار لمراجعته وتوقيعه. '
          'أي تعديل لاحق على المساهمة قبل التوقيع يلغي الإرسال.',
          style: TextStyle(color: context.palette.muted),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إرسال'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(repoProvider).sendForSigning(widget.c.id, await _freshSnapshot());
      refreshAll(ref);
      if (mounted) showMessage(context, 'أُرسل العقد للتوقيع');
    } catch (e) {
      final msg = e.toString().contains('already_signed') ? 'بدأ التوقيع على هذا العقد' : 'تعذّر الإرسال';
      if (mounted) showMessage(context, msg, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openSign(String party, {bool inPerson = false}) =>
      context.push('/contributions/${widget.c.id}/sign?party=$party${inPerson ? '&inPerson=1' : ''}');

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
      final msg = e.toString().contains('no_agreement') ? 'يلزم توقيع الطرفين أو إرفاق نسخة موقعة' : 'تعذّر الاعتماد';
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

  /// سطر حالة توقيع طرف واحد
  Widget _signRow(String party, String name, ContractSignature? sig, {List<Widget> actions = const []}) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: sig != null ? p.okBg : p.neutralBg, shape: BoxShape.circle),
          child: Icon(sig != null ? Icons.check : Icons.draw_outlined, size: 15, color: sig != null ? p.okFg : p.neutralFg),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$party: $name', style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(
              sig == null
                  ? 'بانتظار التوقيع'
                  : 'وُقّع ${sig.signedAtLabel}${sig.inPerson ? ' · حضورياً بحضور ${sig.witnessName ?? ''}' : ''}',
              style: TextStyle(fontSize: 12, color: p.muted),
            ),
          ]),
        ),
        ...actions,
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = widget.c;
    final canAttach = ref.watch(canProvider(Perm.contributionsAdd)) || ref.watch(canProvider(Perm.contributionsEdit));
    final canApprove = ref.watch(canProvider(Perm.contributionsApprove));
    final isInvestor = ref.watch(profileProvider).valueOrNull?.role == 'investor';
    final attached = c.agreementPath != null;
    final sigs = c.isSentForSigning ? (ref.watch(signaturesProvider(c.id)).valueOrNull ?? const []) : const <ContractSignature>[];
    ContractSignature? sigOf(String party) {
      for (final x in sigs) {
        if (x.party == party) return x;
      }
      return null;
    }

    final first = sigOf('first'), second = sigOf('second');
    final fullySigned = first != null && second != null;
    final snap = c.isSentForSigning ? ContractSnapshot.fromMap(c.contractSnapshot!) : null;

    if (!c.isPending) {
      return Panel(
        child: Row(children: [
          Icon(Icons.verified_outlined, color: p.success),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(fullySigned ? 'العقد (موقّع إلكترونياً)' : 'العقد', style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(
                c.approvedAt != null ? 'معتمد في ${date(c.approvedAt!)}' : 'مساهمة قائمة قبل نظام الاعتماد',
                style: TextStyle(fontSize: 12, color: p.muted),
              ),
            ]),
          ),
          if (attached) TextButton(onPressed: _openSigned, child: const Text('المرفق')),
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
            child: Text(
              isInvestor && snap != null && second == null ? 'عقد بانتظار توقيعك' : 'بانتظار الاعتماد',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: p.soonFg),
            ),
          ),
          TextButton(onPressed: _busy ? null : _download, child: const Text('عرض PDF')),
        ]),
        Text(
          isInvestor
              ? 'راجع العقد ثم وقّعه من حسابك. تصبح المساهمة نشطة بعد توقيع الطرفين واعتماد المؤسسة.'
              : 'لا تصبح المساهمة نشطة ولا تُسجَّل عليها دفعات حتى يُوقَّع العقد ويُعتمد.',
          style: TextStyle(fontSize: 12, color: p.soonFg),
        ),
        if (c.approvalNote != null && !isInvestor) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(10)),
            child: Text('ملاحظة المعتمِد: ${c.approvalNote}', style: TextStyle(fontSize: 12.5, color: p.dangerFg)),
          ),
        ],
        const SizedBox(height: 6),
        if (snap != null) ...[
          _signRow('الطرف الأول', snap.signatory, first, actions: [
            if (first == null && canApprove)
              TextButton(onPressed: _busy ? null : () => _openSign('first'), child: const Text('توقيع')),
          ]),
          _signRow('الطرف الثاني', snap.investorName, second, actions: [
            if (second == null && isInvestor)
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(80, 38)),
                onPressed: _busy ? null : () => _openSign('second'),
                child: const Text('توقيع'),
              ),
            if (second == null && !isInvestor && canAttach)
              TextButton(
                onPressed: _busy ? null : () => _openSign('second', inPerson: true),
                child: const Text('توقيع حضوري'),
              ),
          ]),
          if (!isInvestor)
            Text('أُرسل للتوقيع ${c.sentForSigningAt == null ? '' : date(c.sentForSigningAt!)}',
                style: TextStyle(fontSize: 11.5, color: p.muted)),
        ] else if (!isInvestor) ...[
          if (canAttach)
            FilledButton.icon(
              onPressed: _busy ? null : _sendForSigning,
              icon: const Icon(Icons.draw_outlined),
              label: const Text('إرسال للتوقيع الإلكتروني'),
            ),
          const SizedBox(height: 4),
          _step(1, attached ? 'نسخة موقعة يدوياً مرفقة' : 'أو: إرفاق نسخة موقعة يدوياً',
              done: attached,
              sub: attached ? 'صورة أو PDF' : 'نزّل العقد ووقّعه ورقياً ثم أرفقه',
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                if (attached) TextButton(onPressed: _openSigned, child: const Text('عرض')),
                if (canAttach)
                  TextButton(onPressed: _busy ? null : _upload, child: Text(attached ? 'استبدال' : 'إرفاق')),
              ])),
        ] else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text('سيصلك إشعار عندما يكون العقد جاهزاً للتوقيع.', style: TextStyle(fontSize: 12.5, color: p.muted)),
          ),
        if (canApprove) ...[
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy || !(attached || fullySigned) ? null : _approve,
                icon: const Icon(Icons.verified_outlined),
                label: const Text('اعتماد'),
              ),
            ),
            const SizedBox(width: 10),
            OutlinedButton(onPressed: _busy ? null : _return, child: const Text('إرجاع للتصحيح')),
          ]),
          if (!(attached || fullySigned))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('الاعتماد متاح بعد توقيع الطرفين أو إرفاق نسخة موقعة.',
                  style: TextStyle(fontSize: 12, color: p.soonFg)),
            ),
        ],
        const SizedBox(height: 4),
      ]),
    );
  }
}
