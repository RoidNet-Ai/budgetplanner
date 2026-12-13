import 'package:material_ui/material_ui.dart';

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
        c.text = c.text
            .split('')
            .map((ch) {
              final d = int.tryParse(ch);
              return d == null ? ch : '٠١٢٣٤٥٦٧٨٩'[d];
            })
            .join();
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
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          t('Monthly income split', 'تقسيم الدخل الشهري'),
          style: style.headlineSmall,
        ),
        const SizedBox(height: 8),
        Text(
          t(
            'Sample figures in one two-decimal currency. The 50/30/20 split is a teaching heuristic, not advice.',
            'أرقام مثال بعملة واحدة من منزلتين. تقسيم ٥٠ و٣٠ و٢٠ قاعدة تعليمية استرشادية لا نصيحة.',
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t('Inputs', 'المدخلات'), style: style.titleLarge),
                const SizedBox(height: 12),
                input(0, 'Net monthly income', 'صافي الدخل الشهري'),
                input(1, 'Needs percent', 'نسبة الحاجات'),
                input(2, 'Wants percent', 'نسبة الرغبات'),
                input(3, 'Savings percent', 'نسبة الادخار'),
              ],
            ),
          ),
        ),
        if (p == null)
          Text(
            badSum
                ? t(
                    'The three percents must sum to exactly 100. Adjust one of them.',
                    'يجب أن يجمع مجموع النسب الثلاث ١٠٠ بالضبط. عدل إحداها.',
                  )
                : t(
                    'Income with up to two decimals, dot or comma, up to 9,999,999.99. Each percent runs from 0 to 100 with up to two decimals.',
                    'الدخل بمنزلتين كحد أقصى بنقطة أو فاصلة حتى ٩٩٩٩٩٩٩٫٩٩. كل نسبة من ٠ إلى ١٠٠ بمنزلتين كحد أقصى.',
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
                  Text(t('Estimate', 'التقدير'), style: style.titleLarge),
                  const SizedBox(height: 12),
                  row(t('Needs', 'الحاجات'), widget.s.money(p!.needsCents), style),
                  row(t('Wants', 'الرغبات'), widget.s.money(p!.wantsCents), style),
                  row(t('Savings', 'الادخار'), widget.s.money(p!.savingsCents), style),
                  row(
                    t('Sum of the three', 'مجموع الثلاثة'),
                    widget.s.money(p!.sumCents),
                    style,
                  ),
                  row(
                    t(
                      'Savings per year (12 months)',
                      'الادخار السنوي (١٢ شهراً)',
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
              'Each amount rounds half up on its own, so the sum can sit a hundredth off the income; the sum row keeps that visible. The yearly reading is twelve identical sample months.',
              'يقرب كل مبلغ على حدة وعند النصف إلى الأعلى فيمكن أن يبعد المجموع عن الدخل بجزء من مئة؛ يبقي صف المجموع ذلك مرئياً. القراءة السنوية اثنا عشر شهراً نموذجياً متماثلاً.',
            ),
          ),
          Text(
            t(
              'Budget from net income, not gross. Taxes, debts, irregular income and spending tracking are outside this model.',
              'وازن من صافي الدخل لا الإجمالي. الضرائب والديون والدخل غير المنتظم وتتبع الإنفاق خارج هذا النموذج.',
            ),
          ),
        ],
      ],
    );
  }
}
