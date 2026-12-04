import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/common.dart';

/// ملف إثبات مختار (صورة أو PDF)
class PickedProof {
  PickedProof(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

const _maxBytes = 10 * 1024 * 1024;

/// يفتح اختيار ملف الإثبات: صورة الحوالة أو PDF، بحد أقصى 10 ميجابايت
Future<PickedProof?> pickProof(BuildContext context) async {
  final r = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'heic', 'pdf'],
    withData: true,
  );
  final f = r?.files.singleOrNull;
  if (f == null || f.bytes == null) return null;
  if (f.bytes!.length > _maxBytes) {
    if (context.mounted) showMessage(context, 'حجم الملف أكبر من 10 ميجابايت', error: true);
    return null;
  }
  return PickedProof(f.name, f.bytes!);
}

/// يفتح ملف الإثبات في نافذة جديدة برابط مؤقت
Future<void> openProof(BuildContext context, WidgetRef ref, String path) async {
  try {
    final url = await ref.read(repoProvider).proofUrl(path);
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {
    if (context.mounted) showMessage(context, 'تعذّر فتح الملف', error: true);
  }
}

/// تفاصيل دفعة: المبلغ والنوع والتاريخ والمرجع، وعرض الإثبات أو إرفاقه (للمالك)
Future<void> showPaymentDetails(BuildContext context, Payment pay) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PaymentDetails(pay),
    );

class _PaymentDetails extends ConsumerStatefulWidget {
  const _PaymentDetails(this.pay);
  final Payment pay;

  @override
  ConsumerState<_PaymentDetails> createState() => _PaymentDetailsState();
}

class _PaymentDetailsState extends ConsumerState<_PaymentDetails> {
  bool _busy = false;
  String? _path;

  @override
  void initState() {
    super.initState();
    _path = widget.pay.receiptPath;
  }

  Future<void> _attach() async {
    final picked = await pickProof(context);
    if (picked == null) return;
    setState(() => _busy = true);
    try {
      final repo = ref.read(repoProvider);
      final path = await repo.uploadProof(
        contributionId: widget.pay.contributionId,
        bytes: picked.bytes,
        fileName: picked.name,
      );
      await repo.setPaymentProof(widget.pay.id, path);
      refreshAll(ref);
      if (mounted) {
        setState(() => _path = path);
        showMessage(context, 'تم إرفاق الإثبات');
      }
    } catch (_) {
      if (mounted) showMessage(context, 'تعذّر رفع الملف', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pay = widget.pay;
    final canAttach = ref.watch(canProvider(Perm.paymentsAdd));
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(pay.kindLabel, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(children: [
              InfoRow('المبلغ', '${money(pay.amount)} ر.س', valueColor: pay.amount < 0 ? p.dangerFg : p.success),
              InfoRow('التاريخ', date(pay.paidOn)),
              InfoRow('الطريقة', pay.methodLabel),
              InfoRow('المرجع', pay.reference ?? '—', last: pay.notes == null),
              if (pay.notes != null) InfoRow('ملاحظات', pay.notes!, last: true),
            ]),
          ),
          const SizedBox(height: 14),
          if (_path != null)
            OutlinedButton.icon(
              onPressed: () => openProof(context, ref, _path!),
              icon: const Icon(Icons.receipt_long_outlined),
              label: const Text('عرض إثبات السداد'),
            )
          else if (canAttach)
            OutlinedButton.icon(
              onPressed: _busy ? null : _attach,
              icon: const Icon(Icons.attach_file),
              label: Text(_busy ? 'جارٍ الرفع…' : 'إرفاق إثبات السداد'),
            )
          else
            Text('لا يوجد إثبات مرفق لهذه الدفعة', textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
        ]),
      ),
    );
  }
}
