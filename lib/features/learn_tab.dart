import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import '../core/ads/ad_config.dart';
import '../core/ads/ads_init.dart';
import '../core/ads/full_screen_ads.dart';
import '../core/ads/native_ad_card.dart';
import '../core/billing.dart';
import '../core/store.dart';
import '../core/strings.dart';
import 'paywall_page.dart';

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

/// The course as a list, and one lesson on its own screen.
///
/// It used to be all eight lessons stacked in one scroll, each with its own
/// practice question and answer button: eight screens' worth of text on one
/// screen, and no sense of where you were. Now the list says which lessons are
/// done and one lesson fills the screen: read it, answer its question, and the
/// button takes you to the next one.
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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(s.t('course_title'), style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(s.t('course_intro'), style: theme.textTheme.bodyMedium),
        const SizedBox(height: 4),
        // "٢ من ٨", not "٢ / ٨": two slashed numerals in a right-to-left line
        // can be read in either direction, and the wrong reading says eight of
        // two. One direction, both counts named.
        Text(
          s.f('done_line', {
            'done': digits(s, done.length),
            'total': digits(s, lessonCount),
          }),
          style: theme.textTheme.bodyMedium,
        ),
        Text(
          s.f('lesson_free_line', {
            'free': digits(s, freeLessonCount),
            'total': digits(s, lessonCount),
          }),
          key: const ValueKey('lesson-free-line'),
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        // The rewarded way in is visible before the free lessons run out,
        // not only behind a locked lesson's door.
        if (!Billing.isPro.value &&
            [for (var i = 1; i <= lessonCount; i++) i]
                .any((i) => !lessonOpen(widget.store, i)))
          Card(
            child: ListTile(
              key: const ValueKey('learn-rewarded-card'),
              leading: const Icon(Icons.ondemand_video_outlined, size: 32),
              title: Text(s.t('rewarded_card_title')),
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
              leading: CircleAvatar(child: Text(digits(s, i))),
              title: Text(s.t('l${i}_t')),
              trailing: done.contains('l$i')
                  ? Icon(Icons.check_circle, color: theme.colorScheme.primary)
                  : lessonOpen(widget.store, i)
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

/// One lesson: what it says, its practice question, its answer, and the way to
/// the next one.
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

  @override
  State<LessonPage> createState() => _LessonPageState();
}

class _LessonPageState extends State<LessonPage> {
  bool shown = false;

  S get s => widget.s;

  bool get isLast => widget.number >= lessonCount;

  Future<void> next() async {
    final done = {...widget.store.done, 'l${widget.number}'};
    await widget.store.setDone(done);
    // A natural break: at most every third completion, never for Pro.
    FullScreenAds.instance.lessonCompleted();
    if (!mounted) return;
    if (isLast) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) =>
            LessonPage(s: s, store: widget.store, number: widget.number + 1),
      ),
    );
  }

  Future<void> watchRewarded() async {
    // The real rewarded unit is wired in AdConfig. If ads are not ready
    // (no consent, no fill, offline), say so honestly and keep the
    // lesson locked rather than fake a reward.
    if (!AdConfig.isRewardedConfigured || !AdsInit.adsReady.value) {
      debugPrint('${AdsInit.logTag}: rewarded unavailable (not ready)');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.t('lesson_rewarded_unavailable'))),
      );
      return;
    }
    RewardedAd.load(
      adUnitId: AdConfig.rewardedUnitId,
      request: AdRequest(nonPersonalizedAds: AdConfig.nonPersonalized),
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
              await widget.store.unlockRewardedLesson('l${widget.number}');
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final i = widget.number;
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
                const Icon(Icons.lock_outline, size: 48),
                const SizedBox(height: 16),
                Text(
                  s.t('lesson_locked'),
                  key: const ValueKey('lesson-locked'),
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(s.t('lesson_locked_body')),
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
    return Scaffold(
      appBar: AppBar(title: Text('${s.t('lesson')} ${digits(s, i)}')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(s.t('l${i}_t'), style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(s.t('l${i}_b')),
            const SizedBox(height: 16),
            Text(s.t('practice'), style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            Text(s.t('l${i}_q')),
            const SizedBox(height: 12),
            if (shown)
              // The answer gets its own surface: as plain text under the
              // question it read as another sentence of the question.
              Container(
                key: const ValueKey('answer'),
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(s.t('l${i}_a'), style: theme.textTheme.titleMedium),
              )
            else
              OutlinedButton(
                onPressed: () => setState(() => shown = true),
                child: Text(s.t('show_answer')),
              ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: next,
            child: Text(s.t(isLast ? 'finish_course' : 'next_lesson')),
          ),
        ),
      ),
    );
  }
}

/// The number in the digits this locale writes: an Arabic sentence with Latin
/// figures reads as two systems on one screen.
String digits(S s, int value) => s.digits(value);
