import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/insights.dart';
import '../core/period.dart';
import '../core/layout.dart';
import '../core/store.dart';
import '../core/strings.dart';
import 'package:clock/clock.dart';

/// The month report: spending by category with big bars, the biggest
/// category, planned against actual, and a free CSV export. Export is
/// never behind Pro: the data is the person's.
class ReportsPage extends StatelessWidget {
  const ReportsPage({super.key, required this.store, required this.s});
  final Store store;
  final S s;

  Future<void> _export(BuildContext context) async {
    final csv = entriesCsv(
      entries: store.entries,
      categories: store.categories,
      locale: s.code,
    );
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              utf8.encode(csv),
              name: 'budgetplanner.csv',
              mimeType: 'text/csv',
            ),
          ],
          subject: s.t('reports_title'),
        ),
      );
    } catch (_) {
      // A share sheet that cannot open must not take the report down.
      if (context.mounted) {
        await SharePlus.instance.share(ShareParams(text: csv));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final period = buildPeriod(
      categories: store.categories,
      entries: store.entries,
      paydayDay: store.paydayDay,
      anyDay: clock.now(),
      plans: store.plans,
      frame: store.frame,
    );
    final report = periodReport(period);
    final top = report.top;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('reports_title'))),
      body: SafeArea(
        bottom: false,
        child: TwoPane(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          left: [
            // The card keeps its own height. A pane with a single child hands that
            // child the whole pane height, so the summary card stretched to the
            // bottom of a tablet and read as half a page of nothing (Musa, 26
            // December). Aligned to the top it ends where its content ends.
            Align(
              alignment: Alignment.topLeft,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.f('report_planned_actual', {
                        'planned': s.money(report.plannedCents),
                        'spent': s.money(report.spentCents),
                      }),
                      key: const ValueKey('report-planned-actual'),
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      report.spentCents > report.plannedCents
                          ? s.f('report_over', {
                              'amount': s.money(
                                report.spentCents - report.plannedCents,
                              ),
                            })
                          : s.f('report_under', {
                              'amount': s.money(
                                report.plannedCents - report.spentCents,
                              ),
                            }),
                      style: theme.textTheme.bodyLarge,
                    ),
                    if (top != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        s.t('report_top'),
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        '${top.category.name(s.code)} · ${s.money(top.spentCents)}',
                        key: const ValueKey('report-top'),
                        style: theme.textTheme.headlineSmall,
                      ),
                    ],
                  ],
                ),
                ),
              ),
            ),
          ],
          right: [
            const SizedBox(height: 16),
            if (report.spentCents <= 0)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    s.t('report_empty'),
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
              )
            else
              for (final line in report.lines)
                if (line.spentCents > 0 || line.plannedCents > 0)
                  Card(
                    key: ValueKey('report-${line.category.id}'),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  line.category.name(s.code),
                                  style: theme.textTheme.titleMedium,
                                ),
                              ),
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  s.money(line.spentCents),
                                  style: theme.textTheme.titleLarge,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          // The track is the plan, so a full bar means the
                          // plan is used up and the empty part is what is
                          // left. Scaled to the biggest spend instead, a
                          // category at 41 percent of its plan drew a full
                          // bar next to a card that said "under plan".
                          LinearProgressIndicator(
                            value: line.plannedCents > 0
                                ? (line.spentCents / line.plannedCents).clamp(
                                    0.0,
                                    1.0,
                                  )
                                : (report.maxSpentCents <= 0
                                      ? 0
                                      : line.spentCents / report.maxSpentCents),
                            minHeight: 14,
                            borderRadius: BorderRadius.circular(7),
                            color: line.overCents > 0
                                ? theme.colorScheme.error
                                : null,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            s.f('report_planned_actual', {
                              'planned': s.money(line.plannedCents),
                              'spent': s.money(line.spentCents),
                            }),
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  ),
            const SizedBox(height: 8),
          ],
        ),
      ),
      // Export sits outside the scroll, above the bottom edge: a report with a
      // few categories is taller than the screen, so as the last child of the
      // list the button was cut by the viewport edge until the page was
      // scrolled. Padding the list cannot move an element that is below the
      // fold, so the button is pinned instead and the categories scroll under
      // it. Same action, same key.
      bottomNavigationBar: Material(
        color: theme.colorScheme.surface,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const ValueKey('report-export-csv'),
                      onPressed: () => _export(context),
                      icon: const Icon(Icons.download_outlined),
                      label: Text(s.t('report_export_csv')),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.t('report_csv_note'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
