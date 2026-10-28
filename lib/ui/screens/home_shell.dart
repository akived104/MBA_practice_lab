import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../store_scope.dart';
import 'discover_screen.dart';
import 'faculty/faculty_screen.dart';
import 'home_screen.dart';
import 'insights_screen.dart';
import 'progress_screen.dart';
import 'settings_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _Dest {
  const _Dest(this.label, this.icon, this.selectedIcon, this.page);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget page;
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final faculty = context.store.profile?.role == UserRole.faculty;
    final dests = <_Dest>[
      _Dest('Home', Icons.home_outlined, Icons.home,
          HomeScreen(onNavigate: (i) => setState(() => _index = i))),
      const _Dest('Discover', Icons.explore_outlined, Icons.explore,
          DiscoverScreen()),
      const _Dest('Insights', Icons.newspaper_outlined, Icons.newspaper,
          InsightsScreen()),
      const _Dest('Progress', Icons.insights_outlined, Icons.insights,
          ProgressScreen()),
      if (faculty)
        const _Dest('Faculty', Icons.co_present_outlined, Icons.co_present,
            FacultyScreen()),
      const _Dest('Settings', Icons.settings_outlined, Icons.settings,
          SettingsScreen()),
    ];
    if (_index >= dests.length) _index = 0;
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final body = IndexedStack(
      index: _index,
      children: [for (final d in dests) d.page],
    );
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _index,
              labelType: NavigationRailLabelType.all,
              onDestinationSelected: (i) => setState(() => _index = i),
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Icon(Icons.insights,
                    color: Theme.of(context).colorScheme.primary, size: 32),
              ),
              destinations: [
                for (final d in dests)
                  NavigationRailDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selectedIcon),
                    label: Text(d.label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }
    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          for (final d in dests)
            NavigationDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.selectedIcon),
              label: d.label,
            ),
        ],
      ),
    );
  }
}
