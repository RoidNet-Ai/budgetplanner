import 'package:material_ui/material_ui.dart';

import '../core/ads/banner_ad_bar.dart';
import '../core/double_back_exit.dart';
import '../core/layout.dart';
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
  final _pressAgainToExit = PressAgainToExit();
  S get s => S(widget.store.locale);
  void refresh() => setState(() {});

  /// Back at shell level: from another tab it returns home first; on the
  /// home tab the first press shows the notice and stays, a second press
  /// within 2 seconds exits. Pushed subpages are above this route, so
  /// their back steps back normally and never reaches here.
  void _onBackPressed() {
    if (tab != 0) {
      _pressAgainToExit.reset();
      setState(() => tab = 0);
      return;
    }
    _pressAgainToExit.handle(context, s);
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.store;
    final pages = [
      TodayPage(store: st, s: s),
      PeriodTab(store: st, s: s),
      LearnTab(s: s, store: st),
      SettingsTab(store: st, s: s, onChanged: refresh),
    ];
    final destinations = [
      (Icons.today_outlined, s.t('tab_today')),
      (Icons.calendar_month_outlined, s.t('tab_budget')),
      (Icons.menu_book, s.t('tab_course')),
      (Icons.settings, s.t('tab_settings')),
    ];
    final body = Column(
      children: [
        Expanded(child: pages[tab]),
        const BannerAdBar(),
      ],
    );
    // A tablet has the width for a rail down the side, and the rail leaves the
    // whole height of the screen to the page instead of taking a strip off the
    // bottom of it.
    if (isTabletWidth(context)) {
      final scaffold = Scaffold(
        appBar: AppBar(title: Text(s.t('app_name'))),
        body: SafeArea(
          child: Row(
            children: [
              NavigationRail(
                selectedIndex: tab,
                onDestinationSelected: (v) => setState(() => tab = v),
                labelType: NavigationRailLabelType.all,
                minWidth: 96,
                destinations: [
                  for (final d in destinations)
                    NavigationRailDestination(
                      icon: Icon(d.$1),
                      label: Text(d.$2),
                    ),
                ],
                // The rail used to end under Settings and leave the rest of
                // its height empty. The app's own mark rests at the bottom.
                trailing: Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(6, 0, 6, 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.account_balance_wallet_outlined,
                            size: 32,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              s.t('app_name'),
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(child: body),
            ],
          ),
        ),
      );
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) _onBackPressed();
        },
        child: scaffold,
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _onBackPressed();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(s.t('app_name'))),
        body: SafeArea(child: body),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (v) => setState(() => tab = v),
          destinations: [
            for (final d in destinations)
              NavigationDestination(icon: Icon(d.$1), label: d.$2),
          ],
        ),
      ),
    );
  }
}
