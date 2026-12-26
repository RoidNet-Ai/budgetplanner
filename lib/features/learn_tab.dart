import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import '../core/layout.dart';

import '../core/ads/ad_config.dart';
import '../core/ads/ads_init.dart';
import '../core/ads/full_screen_ads.dart';
import '../core/ads/native_ad_card.dart';
import '../core/billing.dart';
import '../core/period.dart';
import '../core/store.dart';
import '../core/strings.dart';
import 'add_expense.dart';
import 'bills_page.dart';
import 'debts_page.dart';
import 'goals_page.dart';
import 'paydays_page.dart';
import 'paywall_page.dart';
import 'period_tab.dart';
import 'planner_tab.dart';
import 'reports_page.dart';
import 'package:clock/clock.dart';

const lessonCount = 12;

/// Lessons open without Pro or a reward: 35% of the section, capped at 100
/// (12 lessons -> 4 free). The planner, calculator, bills and debts are
/// never gated; only the course beyond the free slice is.
int get freeLessonCount => Billing.freeLessonCount(lessonCount);

bool lessonOpen(Store store, int number) => Billing.lessonOpen(
  number: number,
  freeCount: freeLessonCount,
  rewardedLessons: store.rewardedLessons,
);

/// One icon per lesson, so each lesson looks like itself.
const lessonIcons = <IconData>[
  Icons.search_outlined,
  Icons.pie_chart_outline,
  Icons.today_outlined,
  Icons.calendar_month_outlined,
  Icons.receipt_long_outlined,
  Icons.water_drop_outlined,
  Icons.shield_outlined,
  Icons.flag_outlined,
  Icons.bar_chart_outlined,
  Icons.edit_calendar_outlined,
  Icons.event_repeat_outlined,
  Icons.trending_down_outlined,
];

/// The course as a list, and one lesson as short steps, one idea per page.
class LearnTab extends StatefulWidget {
  const LearnTab({super.key, required this.s, required this.store});
  final S s;
  final Store store;
  @override
  State<LearnTab> createState() => _LearnTabState();
}

class _LearnTabState extends State<LearnTab> {
  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final theme = Theme.of(context);
    final done = widget.store.done;
    return FillListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(s.t('course_title'), style: theme.textTheme.headlineSmall),
        const SizedBox(height: 6),
        Text(s.t('course_intro'), style: theme.textTheme.bodyLarge),
        const SizedBox(height: 10),
        LinearProgressIndicator(
          value: lessonCount == 0 ? 0 : done.length / lessonCount,
          minHeight: 12,
          borderRadius: BorderRadius.circular(6),
        ),
        const SizedBox(height: 8),
        Text(
          s.f('done_line', {
            'done': digits(s, done.length),
            'total': digits(s, lessonCount),
          }),
          style: theme.textTheme.titleMedium,
        ),
        Text(
          s.f('lesson_free_line', {
            'open': digits(s, freeLessonCount),
            'total': digits(s, lessonCount),
          }),
          key: const ValueKey('lesson-free-line'),
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 12),
        // The rewarded way in is visible before the free lessons run out,
        // not only behind a locked lesson's door.
        if (!Billing.isPro.value &&
            [for (var i = 1; i <= lessonCount; i++) i]
                .any((i) => !lessonOpen(widget.store, i)))
          Card(
            color: theme.colorScheme.secondaryContainer,
            child: ListTile(
              key: const ValueKey('learn-rewarded-card'),
              leading: const Icon(Icons.ondemand_video_outlined, size: 36),
              title: Text(
                s.t('rewarded_card_title'),
                style: theme.textTheme.titleMedium,
              ),
              subtitle: Text(s.t('rewarded_card_body')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final locked = [
                  for (var i = 1; i <= lessonCount; i++) i,
                ].firstWhere((i) => !lessonOpen(widget.store, i));
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        LessonPage(s: s, store: widget.store, number: locked),
                  ),
                );
                if (mounted) setState(() {});
              },
            ),
          ),
        for (var i = 1; i <= lessonCount; i++) ...[
          Card(
            child: ListTile(
              key: ValueKey('lesson-$i'),
              leading: CircleAvatar(
                radius: 26,
                backgroundColor: done.contains('l$i')
                    ? theme.colorScheme.primary
                    : theme.colorScheme.primaryContainer,
                child: Icon(
                  done.contains('l$i')
                      ? Icons.check
                      : lessonIcons[i - 1],
                  color: done.contains('l$i')
                      ? theme.colorScheme.onPrimary
                      : theme.colorScheme.onPrimaryContainer,
                ),
              ),
              title: Text(
                s.t('l${i}_t'),
                style: theme.textTheme.titleMedium,
              ),
              subtitle: Text(
                // Free/Pro tags are for a reader who has to choose. A
                // subscriber's list carries neither: eight rows marked Pro in a
                // store frame is the tier boundary drawn across the app.
                Billing.isPro.value
                    ? '${digits(s, i)} · ${s.t('lesson_minutes')}'
                    : '${digits(s, i)} · ${s.t('lesson_minutes')} · '
                        '${i <= freeLessonCount ? s.t('lesson_free_tag') : s.t('lesson_pro_tag')}',
              ),
              trailing: lessonOpen(widget.store, i)
                  ? const Icon(Icons.chevron_right)
                  : const Icon(Icons.lock_outline),
              onTap: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        LessonPage(s: s, store: widget.store, number: i),
                  ),
                );
                if (mounted) setState(() {});
              },
            ),
          ),
          // The native placement sits at the free/locked boundary and
          // collapses to nothing until an ad loads; Pro removes it.
          if (i == freeLessonCount) const NativeAdCard(),
        ],
      ],
    );
  }
}

/// One lesson in 9 short pages: goal, 4 steps, a real example, a common
/// mistake, one action inside the app, then a summary with a question.
/// One idea per page, one main button per page, progress saved so the
/// person can leave and come back to the same page.
class LessonPage extends StatefulWidget {
  const LessonPage({
    super.key,
    required this.s,
    required this.store,
    required this.number,
  });

  final S s;
  final Store store;

  /// 1 to [lessonCount].
  final int number;

  static const pageCount = 9;

  @override
  State<LessonPage> createState() => _LessonPageState();
}

class _LessonPageState extends State<LessonPage> {
  late int page;
  bool shown = false;

  S get s => widget.s;
  int get i => widget.number;
  bool get isLastLesson => i >= lessonCount;
  bool get isLastPage => page >= LessonPage.pageCount - 1;

  @override
  void initState() {
    super.initState();
    page = widget.store.lessonStep(i).clamp(0, LessonPage.pageCount - 1);
  }

  Future<void> go(int next) async {
    setState(() {
      page = next.clamp(0, LessonPage.pageCount - 1);
      if (page < LessonPage.pageCount - 1) shown = false;
    });
    await widget.store.setLessonStep(i, page);
  }

  Future<void> finish() async {
    final done = {...widget.store.done, 'l$i'};
    await widget.store.setDone(done);
    await widget.store.setLessonStep(i, 0);
    // A natural break: at most every third completion, never for Pro.
    FullScreenAds.instance.lessonCompleted();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(s.t('lesson_done_toast'))));
    if (isLastLesson) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => LessonPage(s: s, store: widget.store, number: i + 1),
      ),
    );
  }

  /// The practice step opens the real part of the app the lesson teaches.
  Future<void> tryIt() async {
    final store = widget.store;
    Future<void> push(Widget page) => Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => page));
    switch (i) {
      case 1:
        final result = await showAddExpense(
          context,
          s: s,
          categories: store.categories,
          date: clock.now(),
        );
        if (result != null) {
          final now = clock.now();
          await store.setEntries([
            ...store.entries,
            Entry(
              id: 'e${now.microsecondsSinceEpoch}',
              categoryId: result.categoryId,
              cents: result.cents,
              date: DateTime(now.year, now.month, now.day),
            ),
          ]);
          if (mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(s.t('expense_saved'))));
          }
        }
      case 2:
        await push(
          Scaffold(
            appBar: AppBar(title: Text(s.t('tab_calc'))),
            body: PlannerTab(s: s),
          ),
        );
      case 5:
        await push(BillsPage(store: store, s: s));
      case 6:
      case 9:
        await push(ReportsPage(store: store, s: s));
      case 7:
      case 8:
        await push(GoalsPage(store: store, s: s));
      case 11:
        await push(PaydaysPage(store: store, s: s, today: clock.now()));
      case 12:
        await push(DebtsPage(store: store, s: s));
      default:
        await push(
          Scaffold(
            appBar: AppBar(title: Text(s.t('tab_budget'))),
            body: PeriodTab(store: store, s: s),
          ),
        );
    }
    if (mounted) setState(() {});
  }

  Future<void> watchRewarded() async {
    if (!AdConfig.isRewardedConfigured || !AdsInit.adsReady.value) {
      debugPrint('${AdsInit.logTag}: rewarded unavailable (not ready)');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.t('lesson_rewarded_unavailable'))),
      );
      return;
    }
    RewardedAd.load(
      adUnitId: AdConfig.rewardedUnitId,
      request: AdRequest(nonPersonalizedAds: true),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          debugPrint('${AdsInit.logTag}: rewarded loaded');
          FullScreenAds.instance.noteRewardedShown();
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (ad) => ad.dispose(),
            onAdFailedToShowFullScreenContent: (ad, error) => ad.dispose(),
          );
          ad.show(
            onUserEarnedReward: (ad, reward) async {
              await widget.store.unlockRewardedLesson('l$i');
              if (mounted) setState(() {});
            },
          );
        },
        onAdFailedToLoad: (error) {
          debugPrint(
            '${AdsInit.logTag}: rewarded ${error.code} ${error.message}',
          );
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(s.t('lesson_rewarded_unavailable'))),
            );
          }
        },
      ),
    );
  }

  ({String label, String body, IconData icon}) get current {
    switch (page) {
      case 0:
        return (
          label: s.t('lesson_goal'),
          body: s.t('l${i}_goal'),
          icon: Icons.flag_outlined,
        );
      case 5:
        return (
          label: s.t('lesson_example'),
          body: s.t('l${i}_b'),
          icon: Icons.lightbulb_outline,
        );
      case 6:
        return (
          label: s.t('lesson_mistake'),
          body: s.t('l${i}_mistake'),
          icon: Icons.warning_amber_outlined,
        );
      case 7:
        return (
          label: s.t('lesson_try'),
          body: s.t('l${i}_try'),
          icon: Icons.touch_app_outlined,
        );
      case 8:
        return (
          label: s.t('lesson_summary'),
          body: s.t('l${i}_sum'),
          icon: Icons.check_circle_outline,
        );
      default:
        return (
          label: s.f('lesson_step', {
            'step': digits(s, page),
            'total': digits(s, 4),
          }),
          body: s.t('l${i}_s$page'),
          icon: lessonIcons[i - 1],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Gate every entry point, including a restored or directly pushed
    // route: a locked lesson shows the lock, never its content.
    if (!lessonOpen(widget.store, i)) {
      return Scaffold(
        appBar: AppBar(title: Text('${s.t('lesson')} ${digits(s, i)}')),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.lock_outline, size: 56),
                const SizedBox(height: 16),
                Text(
                  s.t('l${i}_t'),
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  s.t('lesson_locked'),
                  key: const ValueKey('lesson-locked'),
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(s.t('lesson_locked_body'), style: theme.textTheme.bodyLarge),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const ValueKey('lesson-rewarded'),
                    onPressed: watchRewarded,
                    icon: const Icon(Icons.ondemand_video_outlined),
                    label: Text(s.t('lesson_rewarded')),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    key: const ValueKey('lesson-open-pro'),
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              PaywallPage(store: widget.store, s: s),
                        ),
                      );
                      if (mounted) setState(() {});
                    },
                    child: Text(s.t('lesson_open_pro')),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final c = current;
    return Scaffold(
      appBar: AppBar(title: Text('${s.t('lesson')} ${digits(s, i)}')),
      body: SafeArea(
        child: FillListView(
          key: ValueKey('lesson-page-$page'),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            LinearProgressIndicator(
              value: (page + 1) / LessonPage.pageCount,
              minHeight: 12,
              borderRadius: BorderRadius.circular(6),
            ),
            const SizedBox(height: 8),
            // A page of the lesson, not a step of it. The body below counts
            // the four practice steps, so a progress label that also said
            // "step" read as a second, contradicting count: the page showed
            // "Step 2 of 9" above "Step 1 of 4".
            Text(
              s.f('lesson_page', {
                'page': digits(s, page + 1),
                'total': digits(s, LessonPage.pageCount),
              }),
              key: const ValueKey('lesson-progress'),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 20),
            // Programmatic illustration: a soft gradient disc with the
            // lesson icon, gently scaling in. No stock art, no branding.
            Center(
              child: TweenAnimationBuilder<double>(
                key: ValueKey('lesson-art-$page'),
                tween: Tween(begin: 0.85, end: 1),
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOut,
                builder: (context, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: Container(
                  width: 132,
                  height: 132,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        theme.colorScheme.primaryContainer,
                        theme.colorScheme.secondaryContainer,
                      ],
                    ),
                  ),
                  child: Icon(
                    c.icon,
                    size: 64,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            if (page == 0) ...[
              Text(
                s.t('l${i}_t'),
                style: theme.textTheme.headlineMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
            ],
            Text(
              c.label,
              style: theme.textTheme.titleLarge?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              c.body,
              key: const ValueKey('lesson-body'),
              style: theme.textTheme.bodyLarge?.copyWith(fontSize: 20),
            ),
            if (page == 7) ...[
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const ValueKey('lesson-try-button'),
                  onPressed: tryIt,
                  icon: const Icon(Icons.open_in_new),
                  label: Text(s.t('lesson_try_button')),
                ),
              ),
            ],
            if (isLastPage) ...[
              const SizedBox(height: 28),
              Text(s.t('practice'), style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(
                s.t('l${i}_q'),
                style: theme.textTheme.bodyLarge?.copyWith(fontSize: 20),
              ),
              const SizedBox(height: 16),
              if (shown)
                Container(
                  key: const ValueKey('answer'),
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    s.t('l${i}_a'),
                    style: theme.textTheme.titleMedium,
                  ),
                )
              else
                OutlinedButton(
                  key: const ValueKey('lesson-show-answer'),
                  onPressed: () => setState(() => shown = true),
                  child: Text(s.t('show_answer')),
                ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              if (page > 0) ...[
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('lesson-back'),
                    onPressed: () => go(page - 1),
                    child: Text(s.t('lesson_back')),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                flex: 2,
                child: FilledButton(
                  key: const ValueKey('lesson-next'),
                  onPressed: isLastPage ? finish : () => go(page + 1),
                  child: Text(
                    s.t(isLastPage ? 'lesson_finish' : 'lesson_continue'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Numbers are always Latin digits (0-9), Arabic included.
String digits(S s, int value) => s.digits(value);
