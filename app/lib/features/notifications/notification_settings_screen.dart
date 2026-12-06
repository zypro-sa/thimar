import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/push/push.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';

/// إعدادات الإشعارات:
/// - للجميع: تفعيل إشعارات الجوال على هذا الجهاز.
/// - للمالك: مواعيد التنبيه قبل الاستحقاق، ومن يصله التنبيه، وأنواع التنبيهات.
class NotificationSettingsScreen extends ConsumerWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOwner = ref.watch(profileProvider).valueOrNull?.isOwner ?? false;
    final settings = ref.watch(notificationSettingsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('إعدادات الإشعارات')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            const _DevicePushCard(),
            if (isOwner) ...[
              const SizedBox(height: 20),
              asyncView(settings, (s) => _OwnerSettings(s), onRetry: () => ref.invalidate(notificationSettingsProvider)),
            ] else ...[
              const SizedBox(height: 16),
              Panel(
                child: Text(
                  'تصلك تنبيهات قبل مواعيد استحقاق مساهماتك، وعند تسجيل أي دفعة لك. '
                  'مواعيد التنبيه تحددها مؤسسة أفنار.',
                  style: TextStyle(color: context.palette.muted, height: 1.6),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------- إشعارات هذا الجهاز ----------
class _DevicePushCard extends ConsumerStatefulWidget {
  const _DevicePushCard();

  @override
  ConsumerState<_DevicePushCard> createState() => _DevicePushCardState();
}

class _DevicePushCardState extends ConsumerState<_DevicePushCard> {
  bool _busy = false;
  late String _perm = PushSupport.permission;

  Future<void> _enable(String key) async {
    setState(() => _busy = true);
    try {
      // يُستدعى مباشرة من الضغطة (شرط الآيفون لطلب الإذن)
      final sub = await PushSupport.subscribe(key);
      if (sub == null) {
        if (mounted) showMessage(context, 'لم يُمنح الإذن بالإشعارات', error: true);
      } else {
        await ref.read(repoProvider).savePushSubscription(sub);
        if (mounted) showMessage(context, 'تم تفعيل الإشعارات على هذا الجهاز');
      }
    } catch (_) {
      if (mounted) showMessage(context, 'تعذّر تفعيل الإشعارات', error: true);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _perm = PushSupport.permission;
        });
      }
    }
  }

  Future<void> _disable() async {
    setState(() => _busy = true);
    try {
      final endpoint = await PushSupport.unsubscribe();
      if (endpoint != null) await ref.read(repoProvider).deletePushSubscription(endpoint);
      if (mounted) showMessage(context, 'تم إيقاف الإشعارات على هذا الجهاز');
    } catch (_) {
      if (mounted) showMessage(context, 'تعذّر الإيقاف', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final key = ref.watch(vapidKeyProvider).valueOrNull;
    final supported = PushSupport.supported;
    final standalone = PushSupport.standalone;

    final String status;
    Widget? action;
    if (!supported && !standalone) {
      status = 'على الآيفون: أضف التطبيق إلى الشاشة الرئيسية من Safari، ثم افتحه من الأيقونة لتفعيل الإشعارات.';
    } else if (!supported) {
      status = 'هذا الجهاز أو المتصفح لا يدعم إشعارات الجوال.';
    } else if (_perm == 'denied') {
      status = 'الإشعارات مرفوضة لهذا التطبيق. فعّلها من إعدادات الجوال ← الإشعارات ← ثمار.';
    } else if (_perm == 'granted') {
      status = 'مفعّلة على هذا الجهاز.';
      action = TextButton(onPressed: _busy ? null : _disable, child: const Text('إيقاف'));
    } else {
      status = 'غير مفعّلة على هذا الجهاز.';
      action = FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(96, 42)),
        onPressed: (_busy || key == null) ? null : () => _enable(key),
        child: Text(_busy ? '…' : 'تفعيل'),
      );
    }

    return Panel(
      child: Row(children: [
        Icon(_perm == 'granted' ? Icons.notifications_active_outlined : Icons.notifications_off_outlined,
            color: _perm == 'granted' ? p.success : p.muted),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('إشعارات الجوال', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(status, style: TextStyle(fontSize: 12, color: p.muted, height: 1.5)),
          ]),
        ),
        if (action != null) ...[const SizedBox(width: 8), action],
      ]),
    );
  }
}

// ---------- إعدادات المالك ----------
class _OwnerSettings extends ConsumerStatefulWidget {
  const _OwnerSettings(this.initial);
  final NotificationSettings initial;

  @override
  ConsumerState<_OwnerSettings> createState() => _OwnerSettingsState();
}

class _OwnerSettingsState extends ConsumerState<_OwnerSettings> {
  late NotificationSettings _s = widget.initial;
  bool _saving = false;

  static const _presets = [60, 30, 14, 7, 3, 1];

  Future<void> _save(NotificationSettings next) async {
    final prev = _s;
    setState(() {
      _s = next;
      _saving = true;
    });
    try {
      await ref.read(repoProvider).saveNotificationSettings(next);
      ref.invalidate(notificationSettingsProvider);
    } catch (_) {
      if (mounted) {
        setState(() => _s = prev);
        showMessage(context, 'تعذّر حفظ الإعداد', error: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _toggleDay(int d) {
    final days = List.of(_s.remindDays);
    days.contains(d) ? days.remove(d) : days.add(d);
    days.sort((a, b) => b.compareTo(a));
    _save(_s.copyWith(remindDays: days));
  }

  void _toggleInstDay(int d) {
    final days = List.of(_s.installmentRemindDays);
    days.contains(d) ? days.remove(d) : days.add(d);
    days.sort((a, b) => b.compareTo(a));
    _save(_s.copyWith(installmentRemindDays: days));
  }

  Future<void> _addCustom() async {
    final c = TextEditingController();
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تنبيه قبل الاستحقاق بـ'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(suffixText: 'يوم'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(90, 44)),
            onPressed: () => Navigator.pop(ctx, int.tryParse(c.text.trim())),
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
    c.dispose();
    if (v != null && v > 0 && v <= 365 && !_s.remindDays.contains(v)) _toggleDay(v);
  }

  String _dayLabel(int d) => d == 1 ? 'قبل يوم' : (d == 2 ? 'قبل يومين' : (d <= 10 ? 'قبل $d أيام' : 'قبل $d يوماً'));

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final all = {..._presets, ..._s.remindDays}.toList()..sort((a, b) => b.compareTo(a));

    Widget toggle(String title, String sub, bool value, NotificationSettings Function(bool) apply) => SwitchListTile(
          value: value,
          onChanged: _saving ? null : (v) => _save(apply(v)),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(sub, style: TextStyle(fontSize: 12, color: p.muted)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader('التنبيه قبل الاستحقاق'),
      const SizedBox(height: 2),
      Text('اختر متى يصل التنبيه قبل تاريخ استحقاق كل مساهمة. يصل أيضاً تنبيه يوم الاستحقاق.',
          style: TextStyle(fontSize: 12, color: p.muted)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final d in all)
          FilterChip(
            label: Text(_dayLabel(d)),
            selected: _s.remindDays.contains(d),
            showCheckmark: false,
            onSelected: _saving ? null : (_) => _toggleDay(d),
            selectedColor: p.hero,
            backgroundColor: p.surface,
            side: BorderSide(color: _s.remindDays.contains(d) ? p.hero : p.border),
            labelStyle: TextStyle(
              fontWeight: FontWeight.w600,
              color: _s.remindDays.contains(d) ? Colors.white : p.neutralFg,
            ),
          ),
        ActionChip(
          avatar: Icon(Icons.add, size: 18, color: p.primary),
          label: const Text('مدة أخرى'),
          onPressed: _saving ? null : _addCustom,
          backgroundColor: p.surface,
          side: BorderSide(color: p.border),
        ),
      ]),
      const SizedBox(height: 20),
      const SectionHeader('التنبيه قبل كل دفعة'),
      const SizedBox(height: 2),
      Text('للمساهمات التي لها جدول دفعات (شهري، ربع سنوي…). يصل أيضاً تنبيه يوم الدفعة.',
          style: TextStyle(fontSize: 12, color: p.muted)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final d in ({...[14, 7, 3, 1], ..._s.installmentRemindDays}.toList()..sort((a, b) => b.compareTo(a))))
          FilterChip(
            label: Text(_dayLabel(d)),
            selected: _s.installmentRemindDays.contains(d),
            showCheckmark: false,
            onSelected: _saving ? null : (_) => _toggleInstDay(d),
            selectedColor: p.hero,
            backgroundColor: p.surface,
            side: BorderSide(color: _s.installmentRemindDays.contains(d) ? p.hero : p.border),
            labelStyle: TextStyle(
              fontWeight: FontWeight.w600,
              color: _s.installmentRemindDays.contains(d) ? Colors.white : p.neutralFg,
            ),
          ),
      ]),
      const SizedBox(height: 20),
      const SectionHeader('من يصله التنبيه'),
      const SizedBox(height: 6),
      Panel(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: [
          toggle('أنا (المالك)', 'تنبيهات استحقاق كل المساهمات', _s.notifyOwner, (v) => _s.copyWith(notifyOwner: v)),
          Divider(color: p.divider, height: 1),
          toggle('المساهمون', 'كل مساهم يصله تنبيه مساهماته فقط', _s.notifyInvestor,
              (v) => _s.copyWith(notifyInvestor: v)),
        ]),
      ),
      const SizedBox(height: 20),
      const SectionHeader('تنبيهات أخرى'),
      const SizedBox(height: 6),
      Panel(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: [
          toggle('عند تسجيل دفعة', 'إشعار المساهم فور تسجيل دفعة له', _s.notifyOnPayment,
              (v) => _s.copyWith(notifyOnPayment: v)),
          Divider(color: p.divider, height: 1),
          toggle('المتأخرات', 'تذكيرك بعد يوم من موعد أي دفعة لم تُسدد، ثم كل أسبوع', _s.overdueReminders,
              (v) => _s.copyWith(overdueReminders: v)),
        ]),
      ),
      const SizedBox(height: 12),
      Text('تُرسل التنبيهات يومياً الساعة 9 صباحاً بتوقيت الرياض.',
          textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: p.muted)),
    ]);
  }
}
