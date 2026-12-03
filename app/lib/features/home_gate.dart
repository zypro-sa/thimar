import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/providers.dart';
import '../widgets/async_view.dart';
import 'investor/investor_shell.dart';
import 'owner/owner_shell.dart';

/// يوجّه المالك إلى لوحته، والمساهم إلى محفظته
class HomeGate extends ConsumerWidget {
  const HomeGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    return Scaffold(
      body: asyncView(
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
          return p.isOwner ? const OwnerShell() : const InvestorShell();
        },
        onRetry: () => ref.invalidate(profileProvider),
      ),
    );
  }
}
