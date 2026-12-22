import 'package:flutter/material.dart';

import '../repo.dart';
import '../theme.dart';
import 'employees_screen.dart';
import 'home_screen.dart';
import 'site_reports_screen.dart';
import 'sites_screen.dart';
import 'users_screen.dart';

/// Estructura principal: la sección activa y la barra de navegación abajo.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _Tab {
  const _Tab(this.icon, this.label, this.builder);
  final IconData icon;
  final String label;
  final WidgetBuilder builder;
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  List<_Tab> get _tabs => [
    _Tab(
      Icons.home_outlined,
      'Inicio',
      (_) => const HomeScreen(),
    ),
    _Tab(
      Icons.folder_outlined,
      'Por sitio',
      (_) => const SitesReportsScreen(),
    ),
    _Tab(
      Icons.apartment_outlined,
      'Sitios',
      (_) => const SitesScreen(),
    ),
    _Tab(
      Icons.people_outline_rounded,
      'Personal',
      (_) => const EmployeesScreen(),
    ),
    if (Repo.instance.isAdmin)
      _Tab(
        Icons.manage_accounts_outlined,
          'Usuarios',
        (_) => const UsersScreen(),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final tabs = _tabs;
    final index = _index.clamp(0, tabs.length - 1);
    return PopScope(
      // Atrás en otra sección vuelve a Inicio antes de salir de la app.
      canPop: index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _index = 0);
      },
      child: Scaffold(
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: KeyedSubtree(
            key: ValueKey(tabs[index].label),
            child: tabs[index].builder(context),
          ),
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: Padding(
            padding: const EdgeInsets.only(top: 1),
            child: NavigationBar(
              selectedIndex: index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: [
                for (final t in tabs)
                  NavigationDestination(icon: Icon(t.icon), label: t.label),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
