import 'package:material_ui/material_ui.dart';

import '../core/layout.dart';
import '../core/strings.dart';
import '../core/budget_math.dart';

class PlannerTab extends StatefulWidget {
  const PlannerTab({super.key, required this.s});
  final S s;
  @override
  State<PlannerTab> createState() => _PlannerTabState();
}

class _PlannerTabState extends State<PlannerTab> {
  final fields = [
    for (final s in ['3000', '50', '30', '20']) TextEditingController(text: s),
  ];
  BudgetResult? p;
  bool badSum = false;
  @override
  void initState() {
    super.initState();
    // The sample figures are shown, not only parsed, so they follow the digits
    // of the interface. Both digit systems parse, so a user typing Latin digits
    // over an Arabic-Indic sample still gets a result.
    if (widget.s.rtl) {
      for (final c in fields) {
        c.text = c.text.split('').map((ch) {
          final d = int.tryParse(ch);
          return d == null ? ch : '0123456789'[d];
        }).join();
      }
    }
    compute();
  }

  @override
  void dispose() {
    for (final c in fields) {
      c.dispose();
    }
    super.dispose();
  }

  String t(String en, String ar) => widget.s.rtl ? ar : en;

  void compute() {
    badSum = false;
    try {
      final n = parsePercent(fields[1].text);
      final w = parsePercent(fields[2].text);
      final s = parsePercent(fields[3].text);
      if (n + w + s != 10000) {
        badSum = true;
        p = null;
        return;
      }
      p = budget(parseMoney(fields[0].text), n, w, s);
    } catch (_) {
      p = null;
    }
  }

  Widget input(int i, String en, String ar) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      key: ValueKey('input$i'),
      controller: fields[i],
      textDirection: TextDirection.ltr,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: t(en, ar),
        border: const OutlineInputBorder(),
      ),
      onChanged: (_) => setState(compute),
    ),
  );

  Widget row(String label, String value, TextTheme style) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(child: Text(label)),
        Text(value, textDirection: TextDirection.ltr, style: style.titleMedium),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme;
    return TwoPane(
      padding: const EdgeInsets.all(20),
      left: [
        Text(
          t('Monthly income split', 'تقسيم الدخل الشهري'),
          style: style.headlineSmall,
        ),
        const SizedBox(height: 8),
        Text(
          t(
            'Example numbers only. The 50/30/20 split is a simple idea to learn from, not financial advice.',
            'أرقام مثال فقط. تقسيم 50/30/20 فكرة بسيطة للتعلم، وليس نصيحة مالية.',
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t('Your numbers', 'أرقامك'), style: style.titleLarge),
                const SizedBox(height: 12),
                input(0, 'Net monthly income', 'صافي الدخل الشهري'),
                input(1, 'Needs percent', 'نسبة الحاجات'),
                input(2, 'Wants percent', 'نسبة الرغبات'),
                input(3, 'Savings percent', 'نسبة الادخار'),
              ],
            ),
          ),
        ),
      ],
      right: [
        if (p == null)
          Text(
            badSum
                ? t(
                    'The 3 percents must add up to 100. Change one of them.',
                    'يجب أن يكون مجموع النسب الـ3 هو 100. غيّر واحدة منها.',
                  )
                : t(
                    'Write your pay like 3000 or 3000.50. Each percent is from 0 to 100.',
                    'اكتب راتبك مثل 3000 أو 3000.50. كل نسبة من 0 إلى 100.',
                  ),
          )
        else ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t('Your split', 'تقسيمك'), style: style.titleLarge),
                  const SizedBox(height: 12),
                  row(
                    t('Needs', 'الحاجات'),
                    widget.s.money(p!.needsCents),
                    style,
                  ),
                  row(
                    t('Wants', 'الرغبات'),
                    widget.s.money(p!.wantsCents),
                    style,
                  ),
                  row(
                    t('Savings', 'الادخار'),
                    widget.s.money(p!.savingsCents),
                    style,
                  ),
                  row(
                    t('Sum of the three', 'مجموع الثلاثة'),
                    widget.s.money(p!.sumCents),
                    style,
                  ),
                  row(
                    t(
                      'Savings per year (12 months)',
                      'الادخار السنوي (12 شهراً)',
                    ),
                    widget.s.money(p!.yearlySavingsCents),
                    style,
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 24),
          Text(
            t(
              'Small rounding can move the total by 0.01. The sum line shows it. The yearly number is 12 months like this one.',
              'التقريب الصغير قد يغيّر المجموع بـ0.01. سطر المجموع يريك ذلك. الرقم السنوي هو 12 شهرًا مثل هذا الشهر.',
            ),
          ),
          Text(
            t(
              'Use the pay that really arrives in your hand, after tax. That is the money you can plan with.',
              'استخدم الراتب الذي يصل إلى يدك فعلًا، بعد الضريبة. هذا هو المال الذي تستطيع التخطيط به.',
            ),
          ),
        ],
      ],
    );
  }
}
