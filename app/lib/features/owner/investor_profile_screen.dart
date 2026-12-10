import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import 'owner_home_screen.dart';

/// ملف المساهم: بياناته، ومساهماته، وحساب الدخول
class InvestorProfileScreen extends ConsumerWidget {
  const InvestorProfileScreen({super.key, required this.investorId});
  final String investorId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final investor = ref.watch(investorProvider(investorId));
    final contributions = ref.watch(investorContributionsProvider(investorId));
    final canEdit = ref.watch(canProvider(Perm.investorsEdit));
    final canAddContribution = ref.watch(canProvider(Perm.contributionsAdd));

    return Scaffold(
      appBar: AppBar(
        title: const Text('ملف المساهم'),
        actions: [
          if (canEdit)
            IconButton(
            tooltip: 'تعديل',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push('/investors/$investorId/edit'),
          ),
        ],
      ),
      floatingActionButton: !canAddContribution
          ? null
          : FloatingActionButton.extended(
        onPressed: () => context.push('/contributions/new?investor=$investorId'),
        icon: const Icon(Icons.add),
        label: const Text('مساهمة جديدة', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        child: asyncView(investor, (inv) {
          final list = contributions.valueOrNull ?? const <Contribution>[];
          final t = Totals(list.where((c) => c.isCounted).toList());
          return RefreshIndicator(
            onRefresh: () async => refreshAll(ref),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
              children: [
                Panel(
                  child: Row(children: [
                    Avatar(inv.fullName, size: 48, filled: true),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(inv.fullName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        Text(
                          inv.phone ?? inv.email ?? '',
                          style: TextStyle(fontSize: 12, color: p.muted),
                        ),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                Panel(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: Column(children: [
                    InfoRow('إجمالي المساهمات', '${money(t.amount)} ر.س'),
                    InfoRow('الإجمالي المستحق', '${money(t.totalDue)} ر.س'),
                    InfoRow('حصل', '${money(t.paid)} ر.س', valueColor: p.success),
                    InfoRow('متبقي', '${money(t.remaining)} ر.س', valueColor: p.accentText, last: true),
                  ]),
                ),
                const SizedBox(height: 12),
                _AccountCard(inv),
                const SizedBox(height: 18),
                const SectionHeader('المساهمات'),
                const SizedBox(height: 6),
                asyncView(contributions, (items) {
                  if (items.isEmpty) {
                    return Panel(child: Text('لا توجد مساهمات لهذا المساهم بعد', style: TextStyle(color: p.muted)));
                  }
                  return Column(children: [
                    for (final c in items) ...[
                      ContributionTile(c, showName: false),
                      const SizedBox(height: 10),
                    ],
                  ]);
                }),
                if (inv.nationality != null || inv.residence != null || inv.nationalId != null) ...[
                  const SizedBox(height: 8),
                  const SectionHeader('بيانات الهوية'),
                  Panel(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    child: Column(children: [
                      InfoRow('الجنسية', inv.nationality ?? '—'),
                      InfoRow('مكان الإقامة', inv.residence ?? '—'),
                      InfoRow('رقم الهوية', inv.nationalId ?? '—', last: true),
                    ]),
                  ),
                ],
                if (inv.bankName != null || inv.iban != null) ...[
                  const SizedBox(height: 8),
                  const SectionHeader('الحساب البنكي'),
                  Panel(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    child: Column(children: [
                      InfoRow('البنك', inv.bankName ?? '—'),
                      InfoRow('الآيبان', inv.iban ?? '—', last: true),
                    ]),
                  ),
                ],
              ],
            ),
          );
        }, onRetry: () => refreshAll(ref)),
      ),
    );
  }
}

/// حالة حساب الدخول للمساهم، وزر إنشائه بكلمة مرور مؤقتة
class _AccountCard extends ConsumerStatefulWidget {
  const _AccountCard(this.inv);
  final Investor inv;

  @override
  ConsumerState<_AccountCard> createState() => _AccountCardState();
}

class _AccountCardState extends ConsumerState<_AccountCard> {
  bool _busy = false;

  String _tempPassword() {
    const chars = 'ABCDEFGHJKMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789';
    final r = Random.secure();
    return List.generate(10, (_) => chars[r.nextInt(chars.length)]).join();
  }

  Future<void> _create() async {
    final password = _tempPassword();
    setState(() => _busy = true);
    try {
      await ref.read(repoProvider).createInvestorAccount(investorId: widget.inv.id, password: password);
      refreshAll(ref);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('تم إنشاء الحساب'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('أرسل هذه البيانات للمساهم، واطلب منه تغيير كلمة المرور بعد أول دخول:'),
            const SizedBox(height: 12),
            SelectableText('البريد: ${widget.inv.email}\nكلمة المرور المؤقتة: $password',
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ]),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(
                    text: 'بيانات دخولك إلى تطبيق ثمار:\nالبريد: ${widget.inv.email}\nكلمة المرور المؤقتة: $password'));
                Navigator.pop(ctx);
                showMessage(context, 'تم النسخ');
              },
              child: const Text('نسخ وإغلاق'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final s = e.toString();
      final msg = s.contains('already') ? 'يوجد حساب بهذا البريد مسبقاً' : 'تعذّر إنشاء الحساب';
      showMessage(context, msg, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final inv = widget.inv;
    final (icon, title, sub) = inv.hasAccount
        ? (Icons.verified_user_outlined, 'لديه حساب دخول', inv.email ?? '')
        : inv.email == null
            ? (Icons.no_accounts_outlined, 'لا يوجد حساب دخول', 'أضف بريداً للمساهم ليتمكن من الدخول')
            : (Icons.person_add_alt_outlined, 'لا يوجد حساب دخول', inv.email!);
    return Panel(
      child: Row(children: [
        Icon(icon, color: inv.hasAccount ? p.success : p.muted),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(sub, style: TextStyle(fontSize: 12, color: p.muted)),
          ]),
        ),
        if (!inv.hasAccount && inv.email != null && ref.watch(canProvider(Perm.investorsEdit)))
          TextButton(
            onPressed: _busy ? null : _create,
            child: Text(_busy ? '…' : 'إنشاء حساب', style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
      ]),
    );
  }
}
