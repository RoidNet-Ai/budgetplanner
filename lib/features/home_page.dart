import 'package:material_ui/material_ui.dart';

import '../core/store.dart';
import '../core/strings.dart';
import 'learn_tab.dart';
import 'period_tab.dart';
import 'planner_tab.dart';
import 'settings_tab.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.store, this.initialTab = 0});
  final Store store;
  final int initialTab;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late int tab = widget.initialTab;
  S get s => S(widget.store.locale);
  void refresh() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final st = widget.store;
    final pages = [
      PeriodTab(store: st, s: s),
      PlannerTab(s: s),
      LearnTab(s: s, store: st),
      SettingsTab(store: st, s: s, onChanged: refresh),
    ];
    return Directionality(
      textDirection: s.rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(s.t('app_name'))),
        body: SafeArea(child: pages[tab]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (v) => setState(() => tab = v),
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.calendar_month_outlined),
              label: s.t('tab_period'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.calculate_outlined),
              label: s.t('tab_calc'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.menu_book),
              label: s.t('tab_course'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.settings),
              label: s.t('tab_settings'),
            ),
          ],
        ),
      ),
    );
  }
}
