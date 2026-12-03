import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/providers.dart';
import '../widgets/async_view.dart';
import 'investor/portfolio_screen.dart';
import 'owner/owner_home_screen.dart';

/// الصفحة الرئيسية: لوحة المالك، أو محفظة المساهم
class HomeGate extends ConsumerWidget {
  const HomeGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    return asyncView(
      profile,
      (p) {
        if (p == null) {
          return Center(
            child: TextButton(
              onPressed: () => Supabase.instance.client.auth.signOut(),
              child: const Text('تسجيل الخروج'),
            ),
          );
        }
        return p.isOwner ? const OwnerHomeScreen() : const PortfolioScreen();
      },
      onRetry: () => ref.invalidate(profileProvider),
    );
  }
}

/// صفحات خاصة بالمالك: إن فتحها مساهم تظهر له رسالة بدلها
class OwnerOnly extends ConsumerWidget {
  const OwnerOnly({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(profileProvider).valueOrNull;
    if (p == null) return const Center(child: CircularProgressIndicator());
    if (!p.isOwner) return const Center(child: Text('هذه الصفحة متاحة للمالك فقط'));
    return child;
  }
}
