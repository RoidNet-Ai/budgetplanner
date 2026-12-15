import 'package:material_ui/material_ui.dart';

import '../core/ads/banner_ad_bar.dart';
import '../core/store.dart';
import '../core/strings.dart';
import 'learn_tab.dart';
import 'period_tab.dart';
import 'settings_tab.dart';
import 'today_page.dart';

/// Four tabs: Today (the daily number), Budget (the period), Course and
/// Settings. The banner sits above the bottom navigation bar, never
/// behind it.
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
      TodayPage(store: st, s: s),
      PeriodTab(store: st, s: s),
      LearnTab(s: s, store: st),
      SettingsTab(store: st, s: s, onChanged: refresh),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(s.t('app_name'))),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: pages[tab]),
            const BannerAdBar(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (v) => setState(() => tab = v),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.today_outlined),
            label: s.t('tab_today'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.calendar_month_outlined),
            label: s.t('tab_budget'),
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
