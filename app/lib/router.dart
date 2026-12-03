import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'features/auth/login_screen.dart';
import 'features/contribution/contribution_detail_screen.dart';
import 'features/home_gate.dart';
import 'features/owner/contribution_form_screen.dart';
import 'features/owner/investor_form_screen.dart';
import 'features/owner/investor_profile_screen.dart';
import 'features/settings/settings_screen.dart';

/// يعيد تقييم التوجيه عند تسجيل الدخول أو الخروج
class _AuthRefresh extends ChangeNotifier {
  _AuthRefresh() {
    _sub = Supabase.instance.client.auth.onAuthStateChange.listen((_) => notifyListeners());
  }
  late final StreamSubscription<AuthState> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _AuthRefresh();
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) {
      final signedIn = Supabase.instance.client.auth.currentSession != null;
      final atLogin = state.matchedLocation == '/login';
      if (!signedIn) return atLogin ? null : '/login';
      if (atLogin) return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/', builder: (_, __) => const HomeGate()),
      GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
      GoRoute(path: '/investors/new', builder: (_, __) => const InvestorFormScreen()),
      GoRoute(
        path: '/investors/:id',
        builder: (_, s) => InvestorProfileScreen(investorId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/investors/:id/edit',
        builder: (_, s) => InvestorFormScreen(investorId: s.pathParameters['id']),
      ),
      GoRoute(
        path: '/contributions/new',
        builder: (_, s) => ContributionFormScreen(investorId: s.uri.queryParameters['investor']),
      ),
      GoRoute(
        path: '/contributions/:id',
        builder: (_, s) => ContributionDetailScreen(contributionId: s.pathParameters['id']!),
      ),
    ],
  );
});
