import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import 'agreement_fill.dart';
import 'contract_snapshot.dart';
import 'signature_pad.dart';

/// مراجعة العقد وتوقيعه إلكترونياً.
/// [party]: first (المؤسسة) أو second (المساهم). [inPerson]: توقيع المساهم حضورياً على جهاز الموظف.
class SignScreen extends ConsumerWidget {
  const SignScreen({super.key, required this.contributionId, required this.party, this.inPerson = false});
  final String contributionId, party;
  final bool inPerson;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(contributionProvider(contributionId));
    return Scaffold(
      appBar: AppBar(title: const Text('مراجعة العقد وتوقيعه')),
      body: SafeArea(
        child: asyncView(c, (c) {
          if (c.contractSnapshot == null) {
            return const Center(child: Text('العقد لم يُرسل للتوقيع بعد'));
          }
          return _SignBody(c: c, snap: ContractSnapshot.fromMap(c.contractSnapshot!), party: party, inPerson: inPerson);
        }, onRetry: () => ref.invalidate(contributionProvider(contributionId))),
      ),
    );
  }
}

class _SignBody extends ConsumerStatefulWidget {
  const _SignBody({required this.c, required this.snap, required this.party, required this.inPerson});
  final Contribution c;
  final ContractSnapshot snap;
  final String party;
  final bool inPerson;

  @override
  ConsumerState<_SignBody> createState() => _SignBodyState();
}

class _SignBodyState extends ConsumerState<_SignBody> {
  final _scroll = ScrollController();
  bool _readToEnd = false;
  bool _agree = false;
  bool _busy = false;

  bool get _first => widget.party == 'first';
  String get _signerName => _first ? widget.snap.signatory : widget.snap.investorName;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  void _check() {
    if (_readToEnd || !_scroll.hasClients) return;
    final pos = _scroll.position;
    if (pos.maxScrollExtent <= 0 || pos.pixels >= pos.maxScrollExtent - 40) setState(() => _readToEnd = true);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<String?> _askPassword() {
    final ctl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد الهوية'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            widget.inPerson
                ? 'أدخل كلمة مرورك (الموظف) لتأكيد حضور المساهم وتوقيعه أمامك.'
                : 'أدخل كلمة مرور حسابك لتأكيد أنك صاحب التوقيع.',
            style: TextStyle(color: context.palette.muted),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: ctl,
            obscureText: true,
            autofocus: true,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'كلمة المرور'),
            onSubmitted: (v) => Navigator.pop(ctx, v),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تراجع')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
            onPressed: () => Navigator.pop(ctx, ctl.text),
            child: const Text('تأكيد'),
          ),
        ],
      ),
    ).whenComplete(ctl.dispose);
  }

  Future<void> _sign() async {
    if (widget.snap.hash != widget.c.contractHash) {
      showMessage(context, 'نص العقد لا يطابق النسخة المرسلة للتوقيع', error: true);
      return;
    }
    final png = await showSignaturePad(context, signerName: _signerName);
    if (png == null || !mounted) return;
    final password = await _askPassword();
    if (password == null || password.isEmpty || !mounted) return;
    setState(() => _busy = true);
    final repo = ref.read(repoProvider);
    try {
      try {
        await repo.confirmPassword(password);
      } catch (_) {
        if (mounted) showMessage(context, 'كلمة المرور غير صحيحة', error: true);
        return;
      }
      await repo.signContract(
        contributionId: widget.c.id,
        party: widget.party,
        signaturePngBase64: png,
        hash: widget.snap.hash,
        inPerson: widget.inPerson,
        userAgent: '${kIsWeb ? 'web' : 'app'} · ${defaultTargetPlatform.name}',
      );
      refreshAll(ref);
      if (!mounted) return;
      showMessage(context, 'تم التوقيع');
      context.pop();
    } catch (e) {
      final s = e.toString();
      final msg = s.contains('already_signed')
          ? 'سبق توقيع هذا الطرف'
          : s.contains('hash_mismatch') || s.contains('not_sent')
              ? 'تغيّر العقد بعد إرساله، أعد فتحه'
              : s.contains('reauth_required')
                  ? 'انتهت صلاحية التأكيد، أعد المحاولة'
                  : s.contains('forbidden')
                      ? 'ليست لديك صلاحية هذا التوقيع'
                      : 'تعذّر التوقيع، حاول مرة أخرى';
      if (mounted) showMessage(context, msg, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = widget.snap;
    final head = TextStyle(fontWeight: FontWeight.w700, color: p.primary);
    return Column(children: [
      Expanded(
        child: Scrollbar(
          controller: _scroll,
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Row(children: [
                Expanded(child: Text(s.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700))),
                Text('عقد رقم ${s.contractNo}', style: TextStyle(color: p.muted, fontSize: 12)),
              ]),
              const SizedBox(height: 12),
              if (s.intro.isNotEmpty) Text(s.intro, style: const TextStyle(height: 1.8)),
              for (var i = 0; i < s.clauses.length; i++) ...[
                const SizedBox(height: 12),
                Text(s.clauses[i].title.isEmpty ? clauseOrdinal(i) : '${clauseOrdinal(i)}: ${s.clauses[i].title}', style: head),
                const SizedBox(height: 4),
                Text(s.clauses[i].body, style: const TextStyle(height: 1.8)),
              ],
              if (s.closing.isNotEmpty) ...[const SizedBox(height: 12), Text(s.closing, style: const TextStyle(height: 1.8))],
              if (s.schedule.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('جدول الدفعات', style: head),
                const SizedBox(height: 6),
                Panel(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: Column(children: [
                    for (var i = 0; i < s.schedule.length; i++)
                      InfoRow('${s.schedule[i].seq}. ${date(s.schedule[i].dueDate)}', '${money(s.schedule[i].amount)} ر.س',
                          last: i == s.schedule.length - 1),
                  ]),
                ),
              ],
              const SizedBox(height: 16),
              Text('بصمة العقد: ${s.hash.substring(0, 16)}…', style: TextStyle(fontSize: 11, color: p.muted)),
            ],
          ),
        ),
      ),
      Material(
        color: p.surface,
        shape: Border(top: BorderSide(color: p.border)),
        child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CheckboxListTile(
            value: _agree,
            onChanged: _readToEnd ? (v) => setState(() => _agree = v ?? false) : null,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(
              _readToEnd
                  ? (_first
                      ? 'أقر بصفتي ممثلاً عن ${s.company} بأني راجعت العقد وأوافق على جميع بنوده'
                      : 'أقر${widget.inPerson ? ' (المساهم)' : ''} بأني قرأت العقد كاملاً وأوافق على جميع بنوده')
                  : 'مرّر لآخر العقد لتفعيل الإقرار',
              style: const TextStyle(fontSize: 13),
            ),
          ),
          FilledButton.icon(
            onPressed: _busy || !_agree ? null : _sign,
            icon: const Icon(Icons.draw_outlined),
            label: Text(_busy ? 'جارٍ التوقيع…' : 'توقيع العقد: $_signerName'),
          ),
        ]),
        ),
      ),
    ]);
  }
}
