import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../settings/settings_screen.dart';
import 'investors_screen.dart';
import 'owner_home_screen.dart';
import 'payments_screen.dart';
import 'reports_screen.dart';

/// تبويبات المالك: الرئيسية، المساهمون، الدفعات، التقارير، المزيد
class OwnerShell extends StatefulWidget {
  const OwnerShell({super.key});

  @override
  State<OwnerShell> createState() => _OwnerShellState();
}

class _OwnerShellState extends State<OwnerShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: const [
          OwnerHomeScreen(),
          InvestorsScreen(),
          PaymentsScreen(),
          ReportsScreen(),
          SettingsScreen(embedded: true),
        ],
      ),
      floatingActionButton: _tab <= 1
          ? FloatingActionButton(
              tooltip: _tab == 0 ? 'مساهمة جديدة' : 'مساهم جديد',
              onPressed: () => context.push(_tab == 0 ? '/contributions/new' : '/investors/new'),
              child: const Icon(Icons.add, size: 28),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'الرئيسية'),
          NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'المساهمون'),
          NavigationDestination(
              icon: Icon(Icons.payments_outlined), selectedIcon: Icon(Icons.payments), label: 'الدفعات'),
          NavigationDestination(
              icon: Icon(Icons.insert_chart_outlined), selectedIcon: Icon(Icons.insert_chart), label: 'التقارير'),
          NavigationDestination(icon: Icon(Icons.more_horiz), label: 'المزيد'),
        ],
      ),
    );
  }
}
