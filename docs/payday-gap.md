# What a payday budget app does, and what this one did not

Written before the period screen was built, from how the category leaders
describe their own behaviour. Every claim below is sourced. The app's README
admitted four exclusions and had no answer for the features that make a payday
budget usable.

## The gap

| What the leaders do | Source | Before today |
| --- | --- | --- |
| The budget period starts on the day the money arrives, not the first of the month | Goodbudget: "We recommend setting your budget period to match the day you receive your income" (https://goodbudget.com/help/budgeting-with-goodbudget/change-budget-period/) | The app split a monthly income and knew no dates at all |
| Categories are envelopes with a planned amount each | Goodbudget Envelopes; YNAB categories with an assigned amount (https://support.ynab.com/en_us/assigning-your-money-a-guide-SypgkrNJi.md) | One income, three percents, no categories |
| Money left in a category carries into the next period | YNAB: "Any positive Available amounts in your categories will not change... There's nothing you need to do to roll this money over." (https://support.ynab.com/en_us/when-the-month-rolls-over-a-guide-rkyyd6qC9.md) | Nothing carried; there was nothing to carry |
| Overspending is surfaced rather than hidden | YNAB: overspent categories reset to zero at rollover because the money left a real account (same page) | No spending existed to overspend |
| A period view: planned, spent, left | Goodbudget fill-from-income (https://goodbudget.com/help/budgeting-with-goodbudget/fill-from-income/) | A yearly reading of twelve sample months, no period |
| A four-week pay cycle is handled without pretending it is a month | Goodbudget: 13 paychecks a year means budget from one paycheck (https://goodbudget.com/help/customize-your-goodbudget/4-week-paycheck/) | Nothing; the app assumed one month |

## What was built against that list

- A period that starts on a payday day the person sets, held to 1-28 so February
  cannot silently move every period that follows.
- Eight seeded categories with an editable planned amount, stored on the phone.
- Entries recorded against a category and a date.
- A running balance per category: planned plus carried, minus spent.
- Positive balances carry. Negative balances carry too and are marked
  overspent, a deliberate difference from YNAB: YNAB can zero a cash overspend
  because it sees the account the money came from. This app has no accounts, so
  a hidden hole would be a lie.

- Monthly bills, placed inside the period rather than assumed into it. With a
  payday on the 25th a bill due on the 5th belongs to the second month of the
  period and one due on the 26th to the first; a day the month does not have
  uses that month's last day, so a bill on the 31st is 28 February. A bill due
  on the payday itself belongs to the period that starts that day. Paid marks
  are keyed to the period, so a bill comes back unpaid next period.
- Reports across periods: the last six periods, each with its spent against its
  planned and a bar that turns red where a category overspent. Periods before
  the first recorded spending are left out. Carry compounds across the history
  rather than being recomputed per row, so the rows agree with the category
  cards. A row opens that period.
- A pay schedule of its own: a day of the month, or a start date stepped every
  28 days. It is arithmetic over dates and nothing else, so it never re-dates a
  period and never moves a bill. The period screen states how many paydays fall
  in the period it is showing, and a next-paydays view lists the four upcoming
  paydays with the bills due before each and the total due before it.
- A bonus label on a payday, with a category and the person's own planned
  amount on it. The label moves no money: it is not added to any balance and
  not counted in any category plan.
- Spending recorded while an older period is open is dated inside that period,
  not today, and the record dialog states the date before saving.

## Still open

- The four-week cycle, half done. The schedule exists and the payday count and
  the next-paydays view read it, so a person paid every fourth Friday is told
  which paydays fall where. The period itself still starts on a day of the
  month, so their periods still drift against their paydays, and the 13-paycheck
  case that Goodbudget answers by budgeting from one paycheck
  (https://goodbudget.com/help/customize-your-goodbudget/4-week-paycheck/) is
  not modelled in the period arithmetic.
- Debts with interest: named as a category, not amortised.
- Editing an older period, half done. Spending now lands in the period on
  screen. A category's planned amount is still one number shared by every
  period, so changing it while looking at an older period changes the plan
  everywhere; a plan per period is a data-model change and is not done.
