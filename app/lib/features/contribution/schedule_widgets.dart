import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';

/// ألوان حالة القسط
(Color, Color) scheduleColors(BuildContext context, String status) {
  final p = context.palette;
  return switch (status) {
    'paid' => (p.okBg, p.okFg),
    'partial' => (p.soonBg, p.soonFg),
    'due' => (p.warnBg, p.warnFg),
    'overdue' => (p.dangerBg, p.dangerFg),
    _ => (p.neutralBg, p.neutralFg),
  };
}

/// جدول الأقساط: الرقم، التاريخ، المبلغ، المسدد، الحالة
class ScheduleTable extends StatelessWidget {
  const ScheduleTable(this.items, {super.key, this.onTap, this.preview = false, this.maxRows});
  final List<ScheduleItem> items;
  final void Function(ScheduleItem item)? onTap;

  /// معاينة قبل الحفظ (بلا حالة ولا مسدد)
  final bool preview;
  final int? maxRows;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shown = maxRows == null || items.length <= maxRows! ? items : items.take(maxRows! - 1).toList();
    final hidden = items.length - shown.length;
    final head = TextStyle(fontSize: 11, color: p.muted, fontWeight: FontWeight.w600);

    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      child: Column(children: [
        Row(children: [
          SizedBox(width: 28, child: Text('#', style: head)),
          Expanded(flex: 3, child: Text('التاريخ', style: head)),
          Expanded(flex: 3, child: Text('المبلغ', style: head)),
          Expanded(flex: 3, child: Text(preview ? 'منه رأس مال' : 'الحالة', style: head)),
        ]),
        const SizedBox(height: 4),
        for (final it in shown)
          InkWell(
            onTap: onTap == null ? null : () => onTap!(it),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: p.divider))),
              child: Row(children: [
                SizedBox(width: 28, child: Text('${it.seq}', style: TextStyle(fontSize: 12, color: p.muted))),
                Expanded(flex: 3, child: Text(date(it.dueDate), style: const TextStyle(fontSize: 13))),
                Expanded(
                  flex: 3,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(money(it.amount), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    if (!preview && it.status == 'partial' || (!preview && it.status == 'overdue' && it.paidAmount > 0))
                      Text('متبقي ${money(it.remaining)}', style: TextStyle(fontSize: 11, color: p.accentText)),
                  ]),
                ),
                Expanded(
                  flex: 3,
                  child: preview
                      ? Text(it.principalPart > 0 ? money(it.principalPart) : '—',
                          style: TextStyle(fontSize: 12, color: p.muted))
                      : Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: () {
                            final (bg, fg) = scheduleColors(context, it.status);
                            return StatusChip(label: it.statusLabel, bg: bg, fg: fg);
                          }(),
                        ),
                ),
              ]),
            ),
          ),
        if (hidden > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: Text('… و$hidden دفعات أخرى حتى ${date(items.last.dueDate)}',
                style: TextStyle(fontSize: 12, color: p.muted)),
          ),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
          child: Row(children: [
            Text('${items.length} ${items.length == 1 ? 'دفعة' : 'دفعات'}',
                style: TextStyle(fontSize: 12, color: p.muted)),
            const SizedBox(width: 8),
            Expanded(
              child: Text('الإجمالي ${money(items.fold<double>(0, (s, x) => s + x.amount))} ر.س',
                  textAlign: TextAlign.end, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ]),
    );
  }
}
