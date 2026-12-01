import 'package:material_ui/material_ui.dart';

import '../core/store.dart';
import '../core/strings.dart';

const lessonCount = 8;

class LearnTab extends StatefulWidget {
  const LearnTab({super.key, required this.s, required this.store});
  final S s;
  final Store store;
  @override
  State<LearnTab> createState() => _LearnTabState();
}

class _LearnTabState extends State<LearnTab> {
  final shown = <int>{};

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
        Text(
          '${done.length} / $lessonCount ${s.t('done_count')}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        for (var i = 1; i <= lessonCount; i++)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${s.t('lesson')} $i: ${s.t('l${i}_t')}',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(s.t('l${i}_b')),
                  const SizedBox(height: 10),
                  Text(s.t('practice'), style: theme.textTheme.labelLarge),
                  Text(s.t('l${i}_q')),
                  const SizedBox(height: 6),
                  if (shown.contains(i))
                    Text(s.t('l${i}_a'), style: theme.textTheme.titleSmall)
                  else
                    OutlinedButton(
                      onPressed: () => setState(() => shown.add(i)),
                      child: Text(s.t('show_answer')),
                    ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: done.contains('l$i'),
                    title: Text(s.t('mark_done')),
                    onChanged: (v) async {
                      final n = {...done};
                      v == true ? n.add('l$i') : n.remove('l$i');
                      await widget.store.setDone(n);
                      setState(() {});
                    },
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
