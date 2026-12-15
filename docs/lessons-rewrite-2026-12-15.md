# Lessons rewrite (Muhammad's verdict on 1.0.1+5)

Muhammad: «الدروس اشعر انها غير مفيدة وانني لم افهمها يعني سطر واحد درس ما هذا الدرس التافه».
He was right. Measured before the rewrite (title + body + question + answer):

- English: 49-142 words per lesson, average 78. Body alone 33-104 words, one paragraph.
- Arabic: 40-122 words per lesson, average 60. Body alone 23-86 words, one paragraph.
- One screen, one paragraph, one question. No goal, no steps, no example walk-through, no practice inside the app.

After the rewrite (1.0.2+6), every one of the 12 lessons, both languages:

- 9 pages: goal, 4 steps (one idea per page), real example with numbers and currency, common mistake, one action inside the app (opens the real feature), summary + question/answer.
- English: 217-261 words per lesson, average 244.
- Arabic: 181-227 words per lesson, average 197. Latin digits 0-9 only.
- Progress bar, page saved per lesson (leave and resume), completion saved, free 4/12, rewarded opens one, Pro opens all.
- Simple language everywhere: short sentences, no jargon. Examples: "cash-flow forecast" -> "money forecast"; "snowball/avalanche" -> "smallest debt first / highest interest first"; «توقّع التدفق النقدي» -> «توقع المال»; «قاعدة استرشادية» removed.
- Guarded by test/lesson_content_test.dart: minimum words, example numbers, no Arabic-Indic digits, no visible phone number, no jargon list.

Expense control added in the same build: edit/delete expenses with confirmation, search/filter/sort, add/rename/delete groups (expenses move, never lost), edit goals/bills/income, reset period and reset all with backup file first and explicit confirmation. All free, never behind Pro. Guarded by test/expense_control_test.dart.
