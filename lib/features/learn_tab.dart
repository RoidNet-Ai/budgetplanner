import 'package:material_ui/material_ui.dart';

import '../core/store.dart';
import '../core/strings.dart';

const lessonCount = 8;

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
        Text(s.t('course_intro'), style: theme.textTheme.bodySmall),
        const SizedBox(height: 4),
        // "٢ من ٨", not "٢ / ٨": two slashed numerals in a right-to-left line
        // can be read in either direction, and the wrong reading says eight of
        // two. One direction, both counts named.
        Text(
          s.f('done_line', {
            'done': digits(s, done.length),
            'total': digits(s, lessonCount),
          }),
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        for (var i = 1; i <= lessonCount; i++)
          Card(
            child: ListTile(
              key: ValueKey('lesson-$i'),
              leading: CircleAvatar(child: Text(digits(s, i))),
              title: Text(s.t('l${i}_t')),
              trailing: done.contains('l$i')
                  ? Icon(Icons.check_circle, color: theme.colorScheme.primary)
                  : const Icon(Icons.chevron_right),
              onTap: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => LessonPage(s: s, store: widget.store, number: i),
                  ),
                );
                if (mounted) setState(() {});
              },
            ),
          ),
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
    if (!mounted) return;
    if (isLast) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => LessonPage(
          s: s,
          store: widget.store,
          number: widget.number + 1,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final i = widget.number;
    // A pushed route sits above the home screen's Directionality, so an Arabic
    // lesson would otherwise be laid out left to right.
    return Directionality(
      textDirection: s.rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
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
                  child: Text(
                    s.t('l${i}_a'),
                    style: theme.textTheme.titleMedium,
                  ),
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
      ),
    );
  }
}

/// The number in the digits this locale writes: an Arabic sentence with Latin
/// figures reads as two systems on one screen.
String digits(S s, int value) => s.rtl
    ? '$value'.split('').map((c) {
        final d = int.tryParse(c);
        return d == null ? c : '٠١٢٣٤٥٦٧٨٩'[d];
      }).join()
    : '$value';
