/// UI strings. Locale tables hold every user-visible string (no hardcoded UI text).
const kLocales = ['en', 'ar'];
const localeNames = {'en': 'English', 'ar': 'العربية'};

class S {
  S(this.code);
  final String code;
  bool get rtl => code == 'ar';
  String t(String k) => _tables[code]?[k] ?? _tables['en']![k] ?? k;
  String f(String k, Map<String, Object> v) {
    var s = t(k);
    // Every value goes through the digit formatter, so a figure cannot reach an
    // Arabic sentence in Latin digits by being interpolated here. That is how
    // "تبدأ في اليوم 25" shipped: the call site passed a bare int.
    v.forEach((a, b) => s = s.replaceAll('{$a}', digits(b)));
    return s;
  }

  static Set<String> debugKeys(String l) => _tables[l]!.keys.toSet();

  /// Money as this locale writes it: Arabic-Indic digits and the Arabic
  /// decimal separator in Arabic, Latin digits and a full stop in English.
  ///
  /// The separator matters as much as the digits. U+066B is the Arabic decimal
  /// separator; a full stop between Arabic-Indic digits reads as the end of a
  /// sentence, so ٦٠٠.٠٠ is not the same statement as ٦٠٠٫٠٠.
  String money(int cents, {bool latinDigits = false}) {
    final negative = cents < 0;
    final abs = negative ? -cents : cents;
    final whole = _group('${abs ~/ 100}', groupSeparator);
    final fraction = (abs % 100).toString().padLeft(2, '0');
    final separator = rtl && !latinDigits ? '\u066B' : '.';
    final body = rtl && !latinDigits
        ? '${_toArabicDigits(whole)}$separator${_toArabicDigits(fraction)}'
        : '$whole$separator$fraction';
    // The sign is added here, not by the widget, so it cannot be separated from
    // the number by a line break or by the bidi algorithm.
    return negative ? '-$body' : body;
  }

  /// The thousands separator this locale writes: a comma in English, and the
  /// Arabic thousands separator U+066C in Arabic, which is not the same mark as
  /// the decimal separator and must not be confused with it.
  ///
  /// Grouping lives here so every screen agrees. The amounts that matter in a
  /// budget are the four and five figure ones, and 120000 read as 120000 is a
  /// quantity a person has to count digits to understand.
  String get groupSeparator => rtl ? '\u066C' : ',';

  /// Inserts the separator every three digits from the right.
  static String _group(String digits, String separator) {
    final out = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) out.write(separator);
      out.write(digits[i]);
    }
    return out.toString();
  }

  static String _toArabicDigits(String value) => value.split('').map((c) {
    final d = int.tryParse(c);
    return d == null ? c : '٠١٢٣٤٥٦٧٨٩'[d];
  }).join();

  /// A whole number in the digits this locale writes.
  ///
  /// One place, because a screen that writes its own figures reads as two
  /// numeral systems on one page: the paydays screen said "تبدأ في اليوم 25"
  /// beside "٢٥ ديسمبر", and the cause was a second conversion written inline
  /// that looked up the Arabic digits by an ASCII character, found nothing and
  /// passed the Latin figure through unchanged.
  String digits(Object value) => rtl ? _toArabicDigits('$value') : '$value';

  /// An Arabic count agrees with its noun: one, two, three to ten, and eleven
  /// and up each take a different form. The few and many forms follow the last
  /// two digits, so 103 takes the plural and 111 the singular.
  String arabicCount(
    int n, {
    required String one,
    required String two,
    required String few,
    required String many,
  }) {
    if (n == 1) return one;
    if (n == 2) return two;
    final rest = n % 100;
    final digits = '$n'.split('').map((c) {
      final d = int.tryParse(c);
      return d == null ? c : '٠١٢٣٤٥٦٧٨٩'[d];
    }).join();
    if (rest >= 3 && rest <= 10) return few.replaceAll('{count}', digits);
    return many.replaceAll('{count}', digits);
  }

  static const _tables = {'en': _en, 'ar': _ar};

  static const _en = {
    'app_name': 'Budget Planner',
    'tab_course': 'Course',
    'tab_calc': 'Calculator',
    'tab_settings': 'Settings',
    'tab_period': 'Period',
    'left_this_period': 'Left this period',
    'planned_spent': 'Spent {spent} of {total}',
    'overspent_prefix': 'Over plan:',
    'over_one': 'one category',
    'over_two': 'two categories',
    'over_few': '{count} categories',
    'over_many': '{count} categories',
    'line_plan': 'Plan {planned}',
    'line_spent': 'Spent {spent}',
    'line_carried': 'Carried {carried}',
    'planned_for_period': 'Planned for this period',
    'payday_day': 'Which day does the period start?',
    'payday_hint': 'Pick the day your money arrives, 1 to 28. The 29th, 30th and 31st do not exist in every month, so the period would move.',
    'payday_on': 'Starts on day {day}',
    'payday_cycle_28': 'Every 28 days from {date}',
    'pay_schedule_title': 'How you are paid',
    'pay_schedule_intro':
        'A period starts on the day your money arrives. Changing this now does not move a period you have already used.',
    'pay_cycle_monthly': 'Day of the month',
    'pay_cycle_four_weekly': 'Every 28 days',
    'previous_period': 'Previous period',
    'next_period': 'Next period',
    'add_spending': 'Record spending',
    'recorded_on': 'Recorded on {date}',
    'paydays_none': 'No payday falls in this period. The next one is {date}.',
    'paydays_one': 'One payday in this period: {date}.',
    'paydays_two': 'Two paydays in this period: {date} and {second}.',
    'paydays_more': '{count} paydays in this period: {dates}.',
    'open_paydays': 'See the next paydays',
    'paydays_view_title': 'Next paydays',
    'paydays_view_intro': 'The next four paydays, and the bills that fall due before each one. Nothing here changes a period or a bill.',
    'gap_bills_none': 'No bill falls due before the next payday.',
    'gap_total': 'Due before the next payday',
    'payday_bonus': 'Bonus',
    'payday_bonus_amount_title': 'Your plan for this bonus',
    'payday_bonus_amount_hint':
        'Optional. Leave it empty and only the label is saved. This is your own number, not an amount the app knows.',
    'payday_bonus_plan': 'Your plan:',
    'payday_edit_amount': 'Change your plan amount',
    'payday_mark_bonus': 'Mark as a bonus towards a category',
    'payday_clear_bonus': 'Remove the bonus mark',
    'history_title': 'Recent periods',
    'history_intro': 'The same plan across the periods you have used, newest at the bottom.',
    'bills_title': 'Monthly bills',
    'debts_title': 'Debts with interest',
    'debts_intro':
        'Interest is charged once a month on the balance at the start of the month, at one twelfth of the annual rate, and your payment comes off after it.',
    'debts_open': 'Debts',
    'no_debts':
        'No debts yet. Add what you owe, the annual rate and what you pay each month, and this works out how long it takes and what the interest costs.',
    'debt_name': 'What is it?',
    'debt_principal': 'What you owe now',
    'debt_rate': 'Annual rate, per cent',
    'debt_payment': 'Paid each month',
    'debt_payoff': 'Clears in {months}, interest {interest}',
    'debt_never_clears':
        'This payment does not cover the interest, so the balance never falls. Pay more than {interest} a month to make progress.',
    'debt_month_one': 'month',
    'debt_month_two': 'two months',
    'debt_month_few': '{count} months',
    'debt_month_many': '{count} months',
    'debt_owed': 'Owed {amount}',
    'debt_rate_line': '{rate}% a year, {payment} a month',
    'add_debt': 'Add a debt',
    'edit_debt': 'Change this debt',
    'delete_debt': 'Delete this debt',
    'bills_intro': 'A bill comes back every period until you delete it. Marking it paid only covers this period.',
    'bills_left': 'Still to pay',
    'bill_due_on': 'due {date}',
    'bill_name': 'What is it?',
    'bill_day': 'Day of the month it is due',
    'bill_paid': 'Paid this period',
    'edit_bill': 'Change this bill',
    'add_bill': 'Add a bill',
    'no_bills': 'No bills yet. Add rent or a utility and it returns every period.',
    'delete_bill': 'Delete this bill',
    'amount': 'Amount',
    'category': 'Category',
    'save': 'Save',
    'cancel': 'Cancel',
    'two_decimals': 'Two decimals at most, for example 12.50',
    'course_title': 'Budget split maths',
    'course_intro': 'Twelve original worked lessons. Sample figures only; the split is a heuristic.',
    'lesson': 'Lesson',
    'practice': 'Practice',
    'show_answer': 'Show answer',
    'next_lesson': 'Next lesson',
    'finish_course': 'Finish the course',
    'mark_done': 'Mark lesson as done',
    'done_line': '{done} of {total} lessons done',
    'language': 'Language',
    'privacy': 'Privacy',
    'privacy_note':
        'Everything stays on this phone. No account and no sign-up.',
    'disclaimer': 'Income times each percent in exact hundredths, any split summing to one hundred, rounding artifact shown, yearly reading as twelve sample months. Taxes, debts and tracking excluded.',
    'delete': 'Delete',
    'onboarding_title': 'Plan from payday to payday',
    'onboarding_body': 'Split your income into needs, wants and savings, plan each category for the period that starts on your payday, and keep bills and debts in view. Your figures stay on this phone.',
    'onboarding_free': 'The planner, calculator, bills and debts are free. The first lessons are free too.',
    'onboarding_start': 'Start planning',
    'paywall_title': 'Budget Planner Pro',
    'paywall_body': 'Open every lesson and remove all ads. The planner, calculator, bills, debts and your own data stay free either way.',
    'paywall_benefit_lessons': 'All {total} lessons open',
    'paywall_benefit_ads': 'Remove all ads',
    'paywall_benefit_core': 'Core planning stays free for everyone',
    'paywall_unavailable': 'Plans are not available yet. Nothing is charged and the free part of the app keeps working.',
    'paywall_restore': 'Restore purchases',
    'paywall_restored': 'Purchases restored.',
    'paywall_none': 'No active purchase was found for this account.',
    'paywall_failed': 'That did not go through. You have not been charged by this screen.',
    'paywall_close': 'Continue free',
    'paywall_terms': 'Terms of Use (EULA)',
    'paywall_privacy': 'Privacy Policy',
    'pro_open': 'Budget Planner Pro',
    'pro_active': 'Pro is active: every lesson is open and ads are removed.',
    'lesson_free_line': '{free} of {total} lessons are free',
    'lesson_locked': 'Locked lesson',
    'lesson_locked_body': 'This lesson is part of Pro. Watch a rewarded ad to open this one lesson, or open every lesson with Pro.',
    'lesson_rewarded': 'Watch an ad to open this lesson',
    'lesson_rewarded_unavailable': 'No rewarded ad is available right now, so this lesson stays locked. The free lessons stay open.',
    'lesson_open_pro': 'Open with Pro',
    'l1_t': 'A closed budget example',
    'l1_b': 'A monthly income of 3,000.00 in a two-decimal currency split 50, 30 and 20 per cent gives 1,500.00 for needs, 900.00 for wants and 600.00 for savings. This planner computes the three amounts and a yearly reading. Every figure, including the percents, is editable.',
    'l1_q': 'Needs amount on 3,000.00 at 50 per cent?',
    'l1_a': '1,500.00.',
    'l2_t': 'The split is a heuristic, not a rule',
    'l2_b': 'Fifty, thirty and twenty is a popular teaching split, nothing more. High-rent cities push needs above half; aggressive goals push savings higher. The planner accepts any three percents that sum to one hundred and refuses the rest.',
    'l2_q': 'Must the percents always be 50, 30, 20?',
    'l2_a': 'No. Any three values summing to 100 work.',
    'l3_t': 'Percents of a whole income',
    'l3_b': 'Each amount is the income times its percent divided by one hundred, rounded to the nearest hundredth. Ten per cent of 3,000.00 is 300.00; five per cent is half of that. The planner matches those anchors exactly.',
    'l3_q': 'Amount at 20 per cent of 3,000.00?',
    'l3_a': '600.00.',
    'l4_t': 'Rounding can shift a hundredth',
    'l4_b': 'Each of the three amounts rounds halves up on its own, so their sum can differ from the income by a hundredth either way. The planner shows the sum next to the income so the artifact stays visible instead of being hidden.',
    'l4_q': 'Do the three rounded amounts always sum to the income?',
    'l4_a': 'Not always; rounding can shift a hundredth.',
    'l5_t': 'A year is twelve sample months',
    'l5_b': 'The yearly reading multiplies the monthly amounts by twelve. Real income and prices move across a year, so treat the annual figure as a simple projection of one stable month, not a forecast.',
    'l5_q': 'Yearly savings at 600.00 a month?',
    'l5_a': '7,200.00: twelve sample months.',
    'l6_t': 'Net income is the honest input',
    'l6_b': 'Budget from the money that actually arrives, after tax and payroll deductions. Entering a gross figure inflates every bucket. The planner cannot know your deductions; enter the net amount from a real payslip.',
    'l6_q': 'Which income figure should you enter?',
    'l6_a': 'The net amount that actually arrives.',
    'l7_t': 'What the model leaves out',
    'l7_b': 'Taxes, debt minimums, irregular income, annual bills and shared finances are outside the model. A split is a starting frame; tracking real spending against it is the separate, harder habit the planner does not do for you.',
    'l7_q': 'Does the planner track your spending?',
    'l7_a': 'No. It computes a split; tracking is a separate habit.',
    'l8_t': 'Adjust one lever at a time',
    'l8_b': 'When the split does not fit, move one percent and watch the amounts. Five points from wants to savings on 3,000.00 moves 150.00 a month, 1,800.00 a year. Small lever, honest arithmetic, visible trade-off.',
    'l8_q': 'Effect of moving 5 per cent on 3,000.00?',
    'l8_a': '150.00 a month moves between buckets.',
    'l9_t': 'The period starts on payday',
    'l9_b': 'A budget month that starts on the first is a month you can never quite follow: rent leaves before the money arrives, and the last week is spent waiting. Here the period starts on the day you are paid, so every figure on the screen is money you have. The day is held to 1-28, because the 29th, 30th and 31st do not exist in every month and a period that moves is a period whose numbers move with it.',
    'l9_q': 'Why does the period start on the payday and not on the first?',
    'l9_a': 'Because the money arrives on the payday, so the period holds money you actually have.',
    'l10_t': 'What is left carries, and a hole is shown',
    'l10_b': 'A category that ends the period with money left keeps it: that is the point of planning in envelopes, and it is why the next period shows a carried line. A category that overspends carries too, marked in red, because this app cannot see your bank and a hidden hole would be a lie. Two categories overspent is not a rounding problem; it is a plan that needs one number moved.',
    'l10_q': 'What happens to money left in a category at the end of a period?',
    'l10_a': 'It carries into the next period; an overspend carries too, marked.',
    'l11_t': 'Paid every four weeks is thirteen paydays',
    'l11_b': 'Four weeks is 28 days, and a year holds thirteen of them, so a four-weekly earner is paid thirteen times, not twelve. Each payday also lands two or three days earlier in the month, and once a year a month carries two of them. A budget built on one monthly income quietly under-counts that year by a whole payday. Here the period is anchored on the actual payday and runs 28 days. The yearly reading on the planner screen is still twelve sample months, so for a four-weekly income it under-counts by one payday; the screen says twelve, and it means twelve.',
    'l11_q': 'Paid every four weeks: how many paydays in a year?',
    'l11_a': 'Thirteen. Fifty-two weeks is thirteen periods of four weeks, so one month a year carries two paydays.',
    'l12_t': 'A debt with interest, worked month by month',
    'l12_b': 'A debt of 1,200.00 at 12 per cent a year paying 110.00 a month clears in 12 months and costs 77.11 in interest. Interest is charged on the balance at the start of each month at one twelfth of the annual rate, and the payment comes off after it: that is how a consumer instalment is usually quoted, and it is the reading a person can check against their own statement. A flat rate on the original principal would quote a much smaller number for the same debt, which is why the debts screen states which convention it uses before it shows a figure.',
    'l12_q': 'Interest on 1,200.00 at 12 per cent a year, paying 110.00 a month?',
    'l12_a': '77.11, paid over 12 months. The last payment is smaller, 67.11, because the balance has run down.',
  };

  static const _ar = {
    'app_name': 'مخطط الميزانية',
    'tab_course': 'الدورة',
    'tab_calc': 'الحاسبة',
    'tab_settings': 'الإعدادات',
    'tab_period': 'الفترة',
    'left_this_period': 'المتبقي في هذه الفترة',
    'planned_spent': 'المصروف {spent} من {total}',
    'overspent_prefix': 'تجاوزت',
    'over_one': 'فئة واحدة',
    'over_two': 'فئتان',
    'over_few': '{count} فئات',
    'over_many': '{count} فئة',
    'line_plan': 'المخطط {planned}',
    'line_spent': 'المصروف {spent}',
    'line_carried': 'المرحّل {carried}',
    'planned_for_period': 'المخطط لهذه الفترة',
    'payday_day': 'في أي يوم تبدأ الفترة؟',
    'payday_hint': 'اختر يوم وصول الراتب، من ١ إلى ٢٨. الأيام ٢٩ و٣٠ و٣١ لا توجد في كل شهر، فكانت الفترة ستتزحزح.',
    'payday_on': 'تبدأ في اليوم {day}',
    'payday_cycle_28': 'كل ٢٨ يومًا من {date}',
    'pay_schedule_title': 'كيف يُدفع لك',
    'pay_schedule_intro':
        'تبدأ الفترة في يوم وصول المال. تغيير هذا الآن لا يحرك فترة استخدمتها من قبل.',
    'pay_cycle_monthly': 'يوم من الشهر',
    'pay_cycle_four_weekly': 'كل ٢٨ يومًا',
    'previous_period': 'الفترة السابقة',
    'next_period': 'الفترة التالية',
    'add_spending': 'سجّل مصروفًا',
    'recorded_on': 'يُسجَّل في {date}',
    'paydays_none': 'لا راتب يقع في هذه الفترة. التالي في {date}.',
    'paydays_one': 'راتب واحد في هذه الفترة: {date}.',
    'paydays_two': 'راتبان في هذه الفترة: {date} و{second}.',
    'paydays_more': '{count} رواتب في هذه الفترة: {dates}.',
    'open_paydays': 'انظر الرواتب القادمة',
    'paydays_view_title': 'الرواتب القادمة',
    'paydays_view_intro': 'الرواتب الأربعة القادمة والفواتير التي تستحق قبل كل واحد منها. لا شيء هنا يغير فترة أو فاتورة.',
    'gap_bills_none': 'لا فاتورة تستحق قبل الراتب التالي.',
    'gap_total': 'المستحق قبل الراتب التالي',
    'payday_bonus': 'مكافأة',
    'payday_bonus_amount_title': 'خطتك لهذه المكافأة',
    'payday_bonus_amount_hint':
        'اختياري. اتركه فارغًا فتُحفظ العلامة وحدها. هذا رقمك أنت، وليس مبلغًا يعرفه التطبيق.',
    'payday_bonus_plan': 'خطتك:',
    'payday_edit_amount': 'عدّل مبلغ خطتك',
    'payday_mark_bonus': 'علّمه مكافأة على فئة',
    'payday_clear_bonus': 'أزل علامة المكافأة',
    'history_title': 'الفترات الأخيرة',
    'history_intro': 'الخطة نفسها عبر الفترات التي استخدمتها، الأحدث في الأسفل.',
    'bills_title': 'الفواتير الشهرية',
    'debts_title': 'ديون بفوائد',
    'debts_intro':
        'تُحتسب الفائدة مرة كل شهر على الرصيد في أول الشهر، بواحد من اثني عشر من النسبة السنوية، ثم يُخصم قسطك بعدها.',
    'debts_open': 'الديون',
    'no_debts':
        'لا ديون بعد. أضف ما عليك والنسبة السنوية وما تدفعه شهريًا، ويحسب هذا المدة وتكلفة الفائدة.',
    'debt_name': 'ما هو؟',
    'debt_principal': 'المتبقي عليك الآن',
    'debt_rate': 'النسبة السنوية في المئة',
    'debt_payment': 'المدفوع كل شهر',
    'debt_payoff': 'تُسدَّد في {months}، والفائدة {interest}',
    'debt_never_clears':
        'هذا القسط لا يغطي الفائدة، فالرصيد لا ينقص. ادفع أكثر من {interest} شهريًا لتتقدم.',
    'debt_month_one': 'شهر واحد',
    'debt_month_two': 'شهران',
    'debt_month_few': '{count} أشهر',
    'debt_month_many': '{count} شهرًا',
    'debt_owed': 'المتبقي {amount}',
    'debt_rate_line': '{rate}% سنويًا، {payment} شهريًا',
    'add_debt': 'أضف دَينًا',
    'edit_debt': 'عدّل هذا الدَين',
    'delete_debt': 'احذف هذا الدَين',
    'bills_intro': 'الفاتورة تعود كل فترة حتى تحذفها. تعليمها مدفوعة يخص هذه الفترة فقط.',
    'bills_left': 'المتبقي للدفع',
    'bill_due_on': 'تستحق {date}',
    'bill_name': 'ما هي؟',
    'bill_day': 'يوم الاستحقاق في الشهر',
    'bill_paid': 'مدفوعة هذه الفترة',
    'edit_bill': 'عدّل هذه الفاتورة',
    'add_bill': 'أضف فاتورة',
    'no_bills': 'لا فواتير بعد. أضف الإيجار أو فاتورة خدمة وستعود كل فترة.',
    'delete_bill': 'احذف هذه الفاتورة',
    'amount': 'المبلغ',
    'category': 'الفئة',
    'save': 'حفظ',
    'cancel': 'إلغاء',
    'two_decimals': 'خانتان عشريتان على الأكثر، مثل ١٢٫٥٠',
    'course_title': 'حساب تقسيم الميزانية',
    'course_intro':
        'اثنا عشر درسًا أصليًا محلولًا. أرقام مثال فقط والتقسيم قاعدة استرشادية.',
    'lesson': 'الدرس',
    'practice': 'تدريب',
    'show_answer': 'أظهر الجواب',
    'next_lesson': 'الدرس التالي',
    'finish_course': 'أنهِ الدورة',
    'mark_done': 'علّم الدرس كمنجز',
    'done_line': 'أنجزت {done} من {total} درسًا',
    'language': 'اللغة',
    'privacy': 'الخصوصية',
    'privacy_note': 'كل شيء يبقى على هذا الهاتف. بلا حساب وبلا تسجيل.',
    'disclaimer': 'الدخل في كل نسبة بأجزاء مئة دقيقة وأي تقسيم مجموعه مئة وبيان أثر التقريب وقراءة سنوية لاثني عشر شهراً نموذجياً. الضرائب والديون والتتبع مستثناة.',
    'delete': 'احذف',
    'onboarding_title': 'خطّط من راتب إلى راتب',
    'onboarding_body': 'قسّم دخلك إلى حاجات ورغبات وادخار، وخطّط كل فئة للفترة التي تبدأ يوم راتبك، وأبقِ الفواتير والديون أمامك. أرقامك تبقى على هذا الهاتف.',
    'onboarding_free': 'المخطط والحاسبة والفواتير والديون مجانية، والدروس الأولى مجانية أيضًا.',
    'onboarding_start': 'ابدأ التخطيط',
    'paywall_title': 'مخطط الميزانية برو',
    'paywall_body': 'افتح كل الدروس وأزل كل الإعلانات. المخطط والحاسبة والفواتير والديون وبياناتك تبقى مجانية في الحالتين.',
    'paywall_benefit_lessons': 'كل الدروس الـ{total} مفتوحة',
    'paywall_benefit_ads': 'إزالة كل الإعلانات',
    'paywall_benefit_core': 'التخطيط الأساسي يبقى مجانيًا للجميع',
    'paywall_unavailable': 'الخطط غير متاحة بعد. لن يُخصم شيء والجزء المجاني من التطبيق يبقى يعمل.',
    'paywall_restore': 'استعادة المشتريات',
    'paywall_restored': 'تمت استعادة المشتريات.',
    'paywall_none': 'لم يتم العثور على شراء فعّال لهذا الحساب.',
    'paywall_failed': 'لم تتم العملية. لم يُخصم منك شيء من هذه الشاشة.',
    'paywall_close': 'المتابعة مجانًا',
    'paywall_terms': 'شروط الاستخدام (EULA)',
    'paywall_privacy': 'سياسة الخصوصية',
    'pro_open': 'مخطط الميزانية برو',
    'pro_active': 'برو مفعّل: كل الدروس مفتوحة والإعلانات مزالة.',
    'lesson_free_line': '{free} من {total} دروس مجانية',
    'lesson_locked': 'درس مقفل',
    'lesson_locked_body': 'هذا الدرس ضمن برو. شاهد إعلانًا بمكافأة لفتح هذا الدرس وحده، أو افتح كل الدروس مع برو.',
    'lesson_rewarded': 'شاهد إعلانًا لفتح هذا الدرس',
    'lesson_rewarded_unavailable': 'لا يوجد إعلان مكافأة متاح الآن، فيبقى هذا الدرس مقفلًا. الدروس المجانية تبقى مفتوحة.',
    'lesson_open_pro': 'افتح مع برو',
    'l1_t': 'مثال ميزانية مغلق',
    'l1_b': 'دخل شهري ٣٠٠٠٫٠٠ بعملة من منزلتين مقسم ٥٠ و٣٠ و٢٠ في المئة يعطي ١٥٠٠٫٠٠ للحاجات و٩٠٠٫٠٠ للرغبات و٦٠٠٫٠٠ للادخار. يحسب المخطط المبالغ الثلاثة وقراءة سنوية. كل الأرقام بما فيها النسب قابلة للتعديل.',
    'l1_q': 'كم مبلغ الحاجات من ٣٠٠٠٫٠٠ بنسبة ٥٠ في المئة؟',
    'l1_a': '١٥٠٠٫٠٠.',
    'l2_t': 'التقسيم قاعدة استرشادية لا حكم',
    'l2_b': 'خمسون وثلاثون وعشرون تقسيم تعليمي شائع لا أكثر. المدن غالية الإيجار تدفع الحاجات فوق النصف، والأهداف الجريئة ترفع الادخار. يقبل المخطط أي ثلاث نسب مجموعها مئة ويرفض غيرها.',
    'l2_q': 'هل يجب أن تكون النسب ٥٠ و٣٠ و٢٠ دائماً؟',
    'l2_a': 'لا، أي ثلاث قيم مجموعها ١٠٠ تعمل.',
    'l3_t': 'نسب من الدخل الكامل',
    'l3_b': 'كل مبلغ هو الدخل في نسبته على مئة مقرباً لأقرب جزء من مئة. عشرة في المئة من ٣٠٠٠٫٠٠ هي ٣٠٠٫٠٠ وخمسة في المئة نصفها. يطابق المخطط تلك المراجع بالضبط.',
    'l3_q':
        'كم مبلغ ٢٠ في المئة من ٣٠٠٠٫٠٠؟',
    'l3_a': '٦٠٠٫٠٠.',
    'l4_t': 'قد يزيح التقريب جزءاً من مئة',
    'l4_b': 'تقرب المبالغ الثلاثة كل على حدة والنصف للأعلى فيمكن أن يختلف مجموعها عن الدخل بجزء من مئة في أي اتجاه. يعرض المخطط المجموع بجانب الدخل ليبقى الأثر مرئياً بدل إخفائه.',
    'l4_q': 'هل يجمع المبلغان المقربان الدخل دائماً؟',
    'l4_a': 'ليس دائماً، قد يزيح التقريب جزءاً من مئة.',
    'l5_t': 'السنة اثنا عشر شهراً نموذجياً',
    'l5_b': 'تضرب القراءة السنوية المبالغ الشهرية باثني عشر. الدخل والأسعار الحقيقية تتحرك خلال السنة فاعتبر الرقم السنوي إسقاطاً بسيطاً لشهر واحد مستقر لا توقعاً.',
    'l5_q': 'كم الادخار السنوي بمعدل ٦٠٠٫٠٠ شهرياً؟',
    'l5_a': '٧٢٠٠٫٠٠ أي اثنا عشر شهراً نموذجياً.',
    'l6_t': 'صافي الدخل هو المدخل الصادق',
    'l6_b': 'وازن من المال الذي يصل فعلاً بعد الضريبة واقتطاعات الرواتب. إدخال رقم إجمالي ينفخ كل حصة. لا يمكن للمخطط معرفة اقتطاعاتك؛ أدخل الصافي من قسيمة راتب حقيقية.',
    'l6_q': 'أي رقم دخل تدخل؟',
    'l6_a': 'المبلغ الصافي الذي يصل فعلاً.',
    'l7_t': 'ما يتركه النموذج',
    'l7_b': 'الضرائب والحدود الدنيا للديون والدخل غير المنتظم والفواتير السنوية والمالية المشتركة خارج النموذج. التقسيم إطار بداية، وتتبع الإنفاق الحقيقي مقابله عادة منفصلة أصعب لا يقوم بها المخطط عنك.',
    'l7_q': 'هل يتتبع المخطط إنفاقك؟',
    'l7_a': 'لا، يحسب تقسيماً والتتبع عادة منفصلة.',
    'l8_t': 'عدل رافعة واحدة كل مرة',
    'l8_b': 'عندما لا يناسب التقسيم حرك نسبة واحدة وراقب المبالغ. خمس نقاط من الرغبات إلى الادخار على ٣٠٠٠٫٠٠ تنقل ١٥٠٫٠٠ شهرياً أي ١٨٠٠٫٠٠ سنوياً. رافعة صغيرة وحساب صادق ومقايضة مرئية.',
    'l8_q': 'ما أثر نقل ٥ في المئة على ٣٠٠٠٫٠٠؟',
    'l8_a': 'ينتقل ١٥٠٫٠٠ شهرياً بين الحصص.',
    'l9_t': 'تبدأ الفترة يوم الراتب',
    'l9_b': 'الشهر الذي يبدأ في الأول شهر يصعب تتبعه: يخرج الإيجار قبل وصول المال، ويُقضى الأسبوع الأخير في الانتظار. هنا تبدأ الفترة يوم وصول راتبك، فكل رقم على الشاشة مال بين يديك. واليوم محصور بين ١ و٢٨، لأن ٢٩ و٣٠ و٣١ لا توجد في كل شهر، والفترة التي تتزحزح تتزحزح معها أرقامها.',
    'l9_q': 'لماذا تبدأ الفترة يوم الراتب لا في أول الشهر؟',
    'l9_a': 'لأن المال يصل يوم الراتب، فتحتوي الفترة مالًا تملكه فعلًا.',
    'l10_t': 'المتبقي يُرحَّل والعجز يُظهر',
    'l10_b': 'الفئة التي تنتهي فترتها وفيها مال يبقى لها: هذا معنى التخطيط في مظاريف، ولهذا يعرض التالي سطر المرحّل. والفئة التي تتجاوز تبقى أيضًا وتُعلَّم بالأحمر، لأن التطبيق لا يرى حسابك، والعجز المخفي كذب. تجاوز فئتين ليس مشكلة تقريب، بل خطة تحتاج نقل رقم واحد.',
    'l10_q': 'ما مصير المال المتبقي في فئة عند نهاية الفترة؟',
    'l10_a': 'يُرحَّل إلى الفترة التالية، والتجاوز يُرحَّل أيضًا ويُعلَّم.',
    'l11_t': 'الراتب كل أربعة أسابيع يعني ثلاثة عشر راتبًا',
    'l11_b': 'أربعة أسابيع ٢٨ يومًا، والسنة تحمل ثلاثة عشر منها، فمن يُدفع له كل أربعة أسابيع يتقاضى ثلاثة عشر مرة لا اثنتي عشرة. وكل راتب يقع قبل سابقه بيومين أو ثلاثة في الشهر، ومرة في السنة يحمل شهر راتبين. والخطة المبنية على دخل شهري واحد تُنقص تلك السنة راتبًا كاملًا دون أن تشعر. هنا تُثبَّت الفترة على يوم الراتب الفعلي وتستمر ٢٨ يومًا. والقراءة السنوية في شاشة المخطط تبقى اثني عشر شهرًا نموذجيًا، فلدخل كل أربعة أسابيع تُنقص راتبًا واحدًا؛ والشاشة تقول اثني عشر وتعني اثني عشر.',
    'l11_q': 'إذا كان راتبك كل أربعة أسابيع، فكم راتبًا في السنة؟',
    'l11_a': 'ثلاثة عشر. اثنان وخمسون أسبوعًا هي ثلاثة عشر فترة من أربعة أسابيع، فشهر واحد في السنة يحمل راتبين.',
    'l12_t': 'دين بفائدة، محسوب شهرًا بشهر',
    'l12_b': 'دين قدره ١٬٢٠٠٫٠٠ بفائدة ١٢ بالمئة سنويًا ودفعة ١١٠٫٠٠ شهريًا يُسدَّد في ١٢ شهرًا ويكلّف ٧٧٫١١ فائدة. تُحتسب الفائدة على الرصيد في أول كل شهر بواحد على اثني عشر من المعدل السنوي، ثم تُخصم الدفعة بعدها: هكذا يُعرض القسط الاستهلاكي عادة، وهي القراءة التي يستطيع الشخص مقارنتها بكشف حسابه. والمعدل الثابت على أصل الدين يُظهر رقمًا أصغر بكثير للدين نفسه، ولهذا تذكر شاشة الديون أي طريقة تستخدم قبل أن تعرض أي رقم.',
    'l12_q': 'كم فائدة ١٬٢٠٠٫٠٠ بمعدل ١٢ بالمئة سنويًا ودفعة ١١٠٫٠٠ شهريًا؟',
    'l12_a': '٧٧٫١١ على ١٢ شهرًا. والدفعة الأخيرة أصغر، ٦٧٫١١، لأن الرصيد قد نزل.',
  };
}
