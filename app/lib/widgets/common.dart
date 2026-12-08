import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../data/models.dart';

/// بطاقة بخلفية بيضاء وحد خفيف
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.onTap, this.color, this.borderColor});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color, borderColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: color ?? p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: borderColor ?? p.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

/// شريحة حالة ملونة
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, required this.bg, required this.fg});
  final String label;
  final Color bg, fg;

  factory StatusChip.forContribution(BuildContext context, Contribution c) {
    final p = context.palette;
    final (bg, fg) = switch (c.state()) {
      DueState.overdue => (p.dangerBg, p.dangerFg),
      DueState.soon => c.daysToMaturity() <= 7 ? (p.warnBg, p.warnFg) : (p.soonBg, p.soonFg),
      DueState.active => (p.okBg, p.okFg),
      DueState.completed => (p.neutralBg, p.neutralFg),
      DueState.cancelled => (p.neutralBg, p.neutralFg),
      DueState.pending => (p.soonBg, p.soonFg),
    };
    return StatusChip(label: c.stateLabel(), bg: bg, fg: fg);
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg)),
      );
}

/// صورة رمزية بأول حرف من الاسم
class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 42, this.filled = false});
  final String name;
  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled ? p.hero : p.avatarBg,
        borderRadius: BorderRadius.circular(size * 0.31),
      ),
      child: Text(
        initial(name),
        style: TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: size * 0.38,
          color: filled ? Colors.white : p.primary,
        ),
      ),
    );
  }
}

/// شريط تقدم برتقالي
class ProgressBar extends StatelessWidget {
  const ProgressBar(this.value, {super.key, this.height = 8, this.track});
  final double value;
  final double height;
  final Color? track;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: LinearProgressIndicator(
        value: value,
        minHeight: height,
        backgroundColor: track ?? p.divider,
        valueColor: AlwaysStoppedAnimation(p.accent),
      ),
    );
  }
}

/// عنوان قسم مع رابط اختياري
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action!, style: const TextStyle(fontWeight: FontWeight.w600))),
        ],
      );
}

/// صف "عنوان ← قيمة"
class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key, this.last = false, this.valueColor});
  final String label, value;
  final bool last;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: p.divider))),
      child: Row(
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: p.muted)),
          const Spacer(),
          Flexible(
            child: Text(value,
                textAlign: TextAlign.left,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: valueColor)),
          ),
        ],
      ),
    );
  }
}

/// رقم صغير بعنوان (داخل البطاقة الكحلية أو البيضاء)
class Figure extends StatelessWidget {
  const Figure(this.label, this.value, {super.key, this.labelColor, this.valueColor, this.size = 14});
  final String label, value;
  final Color? labelColor, valueColor;
  final double size;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 11, color: labelColor ?? context.palette.muted)),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(fontSize: size, fontWeight: FontWeight.w600, color: valueColor)),
        ],
      );
}

/// شاشة فارغة بنص وزر اختياري
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action, this.onAction});
  final IconData icon;
  final String title;
  final String? message, action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: p.avatarBg, shape: BoxShape.circle),
            child: Icon(icon, size: 34, color: p.primary),
          ),
          const SizedBox(height: 4),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(message!, textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
          ],
          if (action != null) ...[
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onAction,
              style: FilledButton.styleFrom(minimumSize: const Size(180, 46)),
              child: Text(action!),
            ),
          ],
        ],
      ),
    );
  }
}

void showMessage(BuildContext context, String text, {bool error = false}) {
  final p = context.palette;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(text),
    backgroundColor: error ? p.dangerFg : null,
  ));
}
