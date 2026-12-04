import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/permissions.dart';
import '../data/models.dart';
import '../data/providers.dart';

class _Tab {
  const _Tab(this.path, this.label, this.icon, this.selectedIcon, [this.perm]);
  final String path, label;
  final IconData icon, selectedIcon;
  final String? perm;
}

const _staffTabs = [
  _Tab('/', 'الرئيسية', Icons.home_outlined, Icons.home),
  _Tab('/investors', 'المساهمون', Icons.people_outline, Icons.people, Perm.investorsView),
  _Tab('/payments', 'الدفعات', Icons.payments_outlined, Icons.payments, Perm.paymentsView),
  _Tab('/reports', 'التقارير', Icons.insert_chart_outlined, Icons.insert_chart, Perm.reportsView),
  _Tab('/more', 'المزيد', Icons.more_horiz, Icons.more_horiz),
];

List<_Tab> _tabsFor(Profile p) => p.isInvestor
    ? _investorTabs
    : _staffTabs.where((t) => t.perm == null || p.can(t.perm!)).toList();

const _investorTabs = [
  _Tab('/', 'محفظتي', Icons.account_balance_wallet_outlined, Icons.account_balance_wallet),
  _Tab('/more', 'حسابي', Icons.person_outline, Icons.person),
];

/// الإطار الثابت لكل الصفحات بعد الدخول: شريط التبويبات السفلي يبقى ظاهراً
/// حتى في الصفحات الفرعية (ملف المساهم، تفاصيل المساهمة، النماذج).
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _last = 0;

  int? _indexFor(List<_Tab> tabs, String loc) {
    if (loc == '/' || loc.isEmpty) return 0;
    for (var i = 1; i < tabs.length; i++) {
      if (loc == tabs[i].path || loc.startsWith('${tabs[i].path}/')) return i;
    }
    return null; // صفحات مشتركة مثل تفاصيل المساهمة: يبقى التبويب الأخير
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider).valueOrNull;
    if (profile == null) return widget.child;

    final tabs = _tabsFor(profile);
    final idx = _indexFor(tabs, widget.location) ?? _last.clamp(0, tabs.length - 1);
    _last = idx;

    final loc = widget.location;
    final fab = profile.isInvestor
        ? null
        : loc == '/' && profile.can(Perm.contributionsAdd)
            ? FloatingActionButton(
                tooltip: 'مساهمة جديدة',
                onPressed: () => context.push('/contributions/new'),
                child: const Icon(Icons.add, size: 28),
              )
            : loc == '/investors' && profile.can(Perm.investorsAdd)
                ? FloatingActionButton(
                    tooltip: 'مساهم جديد',
                    onPressed: () => context.push('/investors/new'),
                    child: const Icon(Icons.add, size: 28),
                  )
                : null;

    return Scaffold(
      body: widget.child,
      floatingActionButton: fab,
      bottomNavigationBar: NavigationBar(
        selectedIndex: idx,
        onDestinationSelected: (i) => context.go(tabs[i].path),
        destinations: [
          for (final t in tabs)
            NavigationDestination(icon: Icon(t.icon), selectedIcon: Icon(t.selectedIcon), label: t.label),
        ],
      ),
    );
  }
}
