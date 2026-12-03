import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';

enum _Filter { all, active, soon, done }

class InvestorsScreen extends ConsumerStatefulWidget {
  const InvestorsScreen({super.key});

  @override
  ConsumerState<InvestorsScreen> createState() => _InvestorsScreenState();
}

class _InvestorsScreenState extends ConsumerState<InvestorsScreen> {
  String _q = '';
  _Filter _filter = _Filter.all;

  static const _labels = {
    _Filter.all: 'الكل',
    _Filter.active: 'نشطة',
    _Filter.soon: 'تستحق قريباً',
    _Filter.done: 'مكتملة',
  };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final investors = ref.watch(investorsProvider);
    final contributions = ref.watch(contributionsProvider).valueOrNull ?? const <Contribution>[];

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async => refreshAll(ref),
        child: asyncView(investors, (list) {
          final rows = list.map((i) {
            final mine = contributions.where((c) => c.investorId == i.id && c.status != 'cancelled').toList();
            return _Row(i, mine);
          }).where((r) {
            final q = _q.trim();
            if (q.isNotEmpty &&
                !r.investor.fullName.contains(q) &&
                !(r.investor.phone ?? '').contains(q) &&
                !(r.investor.email ?? '').contains(q.toLowerCase())) {
              return false;
            }
            return switch (_filter) {
              _Filter.all => true,
              _Filter.active => r.open.isNotEmpty,
              _Filter.soon => r.open.any((c) => c.state() == DueState.soon || c.state() == DueState.overdue),
              _Filter.done => r.items.isNotEmpty && r.open.isEmpty,
            };
          }).toList()
            ..sort((a, b) => (a.next?.maturityDate ?? DateTime(9999)).compareTo(b.next?.maturityDate ?? DateTime(9999)));

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
            children: [
              const Text('المساهمون', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              TextField(
                onChanged: (v) => setState(() => _q = v),
                decoration: InputDecoration(
                  hintText: 'ابحث بالاسم أو الجوال أو البريد',
                  prefixIcon: Icon(Icons.search, color: p.muted),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final f in _Filter.values)
                  ChoiceChip(
                    label: Text(_labels[f]!),
                    selected: _filter == f,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _filter = f),
                    selectedColor: p.hero,
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: _filter == f ? Colors.white : p.neutralFg,
                    ),
                    backgroundColor: p.surface,
                    side: BorderSide(color: _filter == f ? p.hero : p.border),
                    shape: const StadiumBorder(),
                  ),
              ]),
              const SizedBox(height: 10),
              Text('${rows.length} مساهماً', style: TextStyle(fontSize: 12, color: p.muted)),
              const SizedBox(height: 8),
              if (list.isEmpty)
                EmptyState(
                  icon: Icons.people_outline,
                  title: 'لا يوجد مساهمون بعد',
                  action: 'إضافة مساهم',
                  onAction: () => context.push('/investors/new'),
                )
              else if (rows.isEmpty)
                EmptyState(icon: Icons.search_off, title: 'لا توجد نتائج')
              else
                for (final r in rows) ...[
                  _InvestorCard(r),
                  const SizedBox(height: 10),
                ],
            ],
          );
        }, onRetry: () => refreshAll(ref)),
      ),
    );
  }
}

class _Row {
  _Row(this.investor, this.items)
      : open = items.where((c) => c.state() != DueState.completed).toList(),
        totals = Totals(items);
  final Investor investor;
  final List<Contribution> items;
  final List<Contribution> open;
  final Totals totals;

  Contribution? get next {
    if (open.isEmpty) return null;
    return (List.of(open)..sort((a, b) => a.maturityDate.compareTo(b.maturityDate))).first;
  }
}

class _InvestorCard extends StatelessWidget {
  const _InvestorCard(this.r);
  final _Row r;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final next = r.next;
    final count = r.items.length;
    final countLabel = count == 0
        ? 'لا توجد مساهمات'
        : count == 1
            ? 'مساهمة واحدة'
            : count == 2
                ? 'مساهمتان'
                : '$count مساهمات';
    return Panel(
      onTap: () => context.push('/investors/${r.investor.id}'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Avatar(r.investor.fullName),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.investor.fullName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              Text(next == null ? countLabel : '$countLabel · يستحق ${date(next.maturityDate)}',
                  style: TextStyle(fontSize: 12, color: p.muted)),
            ]),
          ),
          if (next != null)
            StatusChip.forContribution(context, next)
          else if (count > 0)
            StatusChip(label: 'مكتملة', bg: p.neutralBg, fg: p.neutralFg),
        ]),
        if (count > 0) ...[
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: Figure('المساهمة', money(r.totals.amount), size: 13)),
            Expanded(child: Figure('حصل', money(r.totals.paid), valueColor: p.success, size: 13)),
            Expanded(child: Figure('متبقي', money(r.totals.remaining), valueColor: p.accentText, size: 13)),
          ]),
          const SizedBox(height: 10),
          ProgressBar(r.totals.progress, height: 6),
        ],
      ]),
    );
  }
}
