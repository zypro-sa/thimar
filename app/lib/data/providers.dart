import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/agreement/contract_snapshot.dart';
import 'models.dart';
import 'repository.dart';

final repoProvider = Provider<Repository>((ref) => Repository(Supabase.instance.client));

/// يتغير عند تسجيل الدخول أو الخروج
final authStateProvider = StreamProvider<AuthState>(
  (ref) => Supabase.instance.client.auth.onAuthStateChange,
);

/// معرّف المستخدم الحالي. كل البيانات تعتمد عليه، فتُمسح وتُعاد قراءتها
/// تلقائياً عند تسجيل الخروج أو الدخول بحساب آخر (فلا تظهر بيانات مستخدم سابق).
final sessionUserProvider = Provider<String?>((ref) {
  ref.watch(authStateProvider);
  return Supabase.instance.client.auth.currentUser?.id;
});

final profileProvider = FutureProvider<Profile?>((ref) {
  ref.watch(sessionUserProvider);
  return ref.watch(repoProvider).profile();
});

final investorsProvider = FutureProvider<List<Investor>>((ref) {
  ref.watch(sessionUserProvider);
  return ref.watch(repoProvider).investors();
});

final investorProvider =
    FutureProvider.family<Investor, String>((ref, id) {
  ref.watch(sessionUserProvider);
  return ref.watch(repoProvider).investor(id);
});

final myInvestorProvider = FutureProvider<Investor?>((ref) {
  ref.watch(sessionUserProvider);
  return ref.watch(repoProvider).myInvestor();
});

/// كل المساهمات (للمالك)، أو مساهمات المستخدم الحالي فقط (للمساهم، بحكم الصلاحيات)
final contributionsProvider =
    FutureProvider<List<Contribution>>((ref) {
  ref.watch(sessionUserProvider);
  return ref.watch(repoProvider).contributions();
});

final investorContributionsProvider = FutureProvider.family<List<Contribution>, String>(
  (ref, investorId) {
    ref.watch(sessionUserProvider);
    return ref.watch(repoProvider).contributions(investorId: investorId);
  },
);

final contributionProvider =
    FutureProvider.family<Contribution, String>((ref, id) {
  ref.watch(sessionUserProvider);
  return ref.watch(repoProvider).contribution(id);
});

final paymentsProvider = FutureProvider.family<List<Payment>, String>(
  (ref, contributionId) {
    ref.watch(sessionUserProvider);
    return ref.watch(repoProvider).payments(contributionId: contributionId);
  },
);

final recentPaymentsProvider =
    FutureProvider<List<Payment>>((ref) {
  ref.watch(sessionUserProvider);
  return ref.watch(repoProvider).payments(limit: 50);
});

/// كل الدفعات (للتقارير)
final allPaymentsProvider = FutureProvider<List<Payment>>((ref) {
  ref.watch(sessionUserProvider);
  return ref.watch(repoProvider).payments();
});

/// الإشعارات (تتحدث مباشرة عند وصول إشعار جديد)
final notificationsProvider = StreamProvider<List<AppNotification>>((ref) {
  ref.watch(sessionUserProvider);
  return ref.watch(repoProvider).notificationsStream();
});

final unreadCountProvider = Provider<int>(
  (ref) => ref.watch(notificationsProvider).valueOrNull?.where((n) => !n.isRead).length ?? 0,
);

final notificationSettingsProvider = FutureProvider<NotificationSettings>((ref) {
  ref.watch(sessionUserProvider);
  return ref.watch(repoProvider).notificationSettings();
});

final vapidKeyProvider = FutureProvider<String?>((ref) {
  ref.watch(sessionUserProvider);
  return ref.watch(repoProvider).vapidPublicKey();
});

/// أعضاء الفريق (المالك والمدراء والموظفون)
final teamProvider = FutureProvider<List<Profile>>((ref) {
  ref.watch(sessionUserProvider);
  return ref.watch(repoProvider).team();
});

/// صلاحية المستخدم الحالي
final canProvider = Provider.family<bool, String>(
  (ref, key) => ref.watch(profileProvider).valueOrNull?.can(key) ?? false,
);

/// جدول دفعات مساهمة
final scheduleProvider = FutureProvider.family<List<ScheduleItem>, String>((ref, id) {
  ref.watch(sessionUserProvider);
  return ref.watch(repoProvider).schedule(id);
});

/// كل الأقساط غير المسددة (للتقارير)
final openScheduleProvider = FutureProvider<List<ScheduleItem>>((ref) {
  ref.watch(sessionUserProvider);
  return ref.watch(repoProvider).allSchedule();
});

final agreementTemplateProvider = FutureProvider<AgreementTemplate>((ref) {
  ref.watch(sessionUserProvider);
  return ref.watch(repoProvider).agreementTemplate();
});

/// يحدّث كل البيانات بعد أي إضافة أو تعديل
final signaturesProvider = FutureProvider.family<List<ContractSignature>, String>((ref, id) {
  ref.watch(sessionUserProvider);
  return ref.watch(repoProvider).signatures(id);
});

void refreshAll(WidgetRef ref) {
  ref.invalidate(investorsProvider);
  ref.invalidate(investorProvider);
  ref.invalidate(myInvestorProvider);
  ref.invalidate(contributionsProvider);
  ref.invalidate(investorContributionsProvider);
  ref.invalidate(contributionProvider);
  ref.invalidate(paymentsProvider);
  ref.invalidate(recentPaymentsProvider);
  ref.invalidate(allPaymentsProvider);
  ref.invalidate(teamProvider);
  ref.invalidate(scheduleProvider);
  ref.invalidate(openScheduleProvider);
  ref.invalidate(signaturesProvider);
}
