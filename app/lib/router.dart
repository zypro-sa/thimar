import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'features/app_shell.dart';
import 'features/auth/login_screen.dart';
import 'features/contribution/contribution_detail_screen.dart';
import 'core/permissions.dart';
import 'features/agreement/sign_screen.dart';
import 'features/agreement/template_editor_screen.dart';
import 'features/home_gate.dart';
import 'features/notifications/notification_settings_screen.dart';
import 'features/notifications/notifications_screen.dart';
import 'features/owner/contribution_form_screen.dart';
import 'features/owner/investor_form_screen.dart';
import 'features/owner/investor_profile_screen.dart';
import 'features/owner/investors_screen.dart';
import 'features/owner/payments_screen.dart';
import 'features/owner/reports_screen.dart';
import 'features/profile/profile_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/team/team_screen.dart';

/// يعيد تقييم التوجيه عند تسجيل الدخول أو الخروج
class _AuthRefresh extends ChangeNotifier {
  _AuthRefresh() {
    // نعيد التوجيه فقط عند الدخول أو الخروج الفعلي، لا عند تجديد الرمز أو تحديث البيانات
    _sub = Supabase.instance.client.auth.onAuthStateChange.listen((s) {
      if (s.event == AuthChangeEvent.signedIn ||
          s.event == AuthChangeEvent.signedOut ||
          s.event == AuthChangeEvent.initialSession) {
        notifyListeners();
      }
    });
  }
  late final StreamSubscription<AuthState> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

final _rootKey = GlobalKey<NavigatorState>();
final _shellKey = GlobalKey<NavigatorState>();

/// صفحات التبويبات تفتح بلا حركة انتقال، والصفحات الفرعية بالحركة المعتادة
Page<void> _tab(GoRouterState s, Widget child) => NoTransitionPage(key: s.pageKey, child: child);

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _AuthRefresh();
  ref.onDispose(refresh.dispose);

  return GoRouter(
    navigatorKey: _rootKey,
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
      ShellRoute(
        navigatorKey: _shellKey,
        builder: (context, state, child) => AppShell(location: state.uri.path, child: child),
        routes: [
          // التبويبات
          GoRoute(path: '/', pageBuilder: (_, s) => _tab(s, const HomeGate())),
          GoRoute(path: '/investors', pageBuilder: (_, s) => _tab(s, const RequirePerm(Perm.investorsView, child: InvestorsScreen()))),
          GoRoute(path: '/payments', pageBuilder: (_, s) => _tab(s, const RequirePerm(Perm.paymentsView, child: PaymentsScreen()))),
          GoRoute(path: '/reports', pageBuilder: (_, s) => _tab(s, const RequirePerm(Perm.reportsView, child: ReportsScreen()))),
          GoRoute(path: '/more', pageBuilder: (_, s) => _tab(s, const SettingsScreen(embedded: true))),
          // الصفحات الفرعية
          GoRoute(path: '/more/profile', builder: (_, __) => const ProfileScreen()),
          GoRoute(path: '/more/team', builder: (_, __) => const RequirePerm(Perm.teamView, child: TeamScreen())),
          GoRoute(
            path: '/more/team/:id',
            builder: (_, s) => RequirePerm(Perm.teamView, child: MemberScreen(userId: s.pathParameters['id']!)),
          ),
          GoRoute(
            path: '/more/agreement',
            builder: (_, __) => const RequirePerm(Perm.agreementEdit, child: TemplateEditorScreen()),
          ),
          GoRoute(path: '/notifications', builder: (_, __) => const NotificationsScreen()),
          GoRoute(path: '/more/notifications', builder: (_, __) => const NotificationSettingsScreen()),
          GoRoute(path: '/investors/new', builder: (_, __) => const RequirePerm(Perm.investorsAdd, child: InvestorFormScreen())),
          GoRoute(
            path: '/investors/:id',
            builder: (_, s) => RequirePerm(Perm.investorsView, child: InvestorProfileScreen(investorId: s.pathParameters['id']!)),
          ),
          GoRoute(
            path: '/investors/:id/edit',
            builder: (_, s) => RequirePerm(Perm.investorsEdit, child: InvestorFormScreen(investorId: s.pathParameters['id'])),
          ),
          GoRoute(
            path: '/contributions/new',
            builder: (_, s) =>
                RequirePerm(Perm.contributionsAdd, child: ContributionFormScreen(investorId: s.uri.queryParameters['investor'])),
          ),
          GoRoute(
            path: '/contributions/:id/sign',
            builder: (_, s) => SignScreen(
              contributionId: s.pathParameters['id']!,
              party: s.uri.queryParameters['party'] == 'first' ? 'first' : 'second',
              inPerson: s.uri.queryParameters['inPerson'] == '1',
            ),
          ),
          GoRoute(
            path: '/contributions/:id',
            builder: (_, s) => ContributionDetailScreen(contributionId: s.pathParameters['id']!),
          ),
        ],
      ),
    ],
  );
});
