import 'package:material_ui/material_ui.dart';

import '../core/ads/banner_ad_bar.dart';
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
    // No Directionality here: the app root builds one above the Navigator, so
    // pushed pages and dialogs inherit it too. A wrapper at this level only
    // covers this Scaffold, and everything opened on top of it falls back to
    // left to right in Arabic.
    return Scaffold(
      appBar: AppBar(title: Text(s.t('app_name'))),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: pages[tab]),
            // Collapses to nothing until an ad has loaded, so the layout is
            // the same when ads are off, unfilled or unconfigured.
            const BannerAdBar(),
          ],
        ),
      ),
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
    );
  }
}
