# Calculations

Every money calculation in the app lives in `lib/core/calc/` and is covered by
`test/calc_test.dart`. Money is stored and returned as **int paise**
(₹1 = 100 paise). Rates are passed as percentages (`7.1` = 7.1% p.a.).

## Rounding policy (non-negotiable)

| Product | Boundary | Rule |
|---|---|---|
| FD / RD / bank interest | per credit period | nearest **rupee**, half-up |
| Loan EMI / PMT | instalment | nearest **rupee**, half-up; final instalment absorbs residue |
| GST | tax amount | nearest **paise**, half-up |
| Returns (CAGR/XIRR/IRR) | display | 2 decimal places |

We never accumulate money in a `double`. A `double` is used only for the rate
factor of an exponential (`(1 + r/n)^t`) and is rounded to a paise/rupee
boundary immediately afterwards.

## Loan / EMI

```
r = annualRate / 12 / 100
EMI = P · r · (1+r)^n / ((1+r)^n − 1)          (r > 0)
EMI = P / n                                     (r = 0)
```

**Worked example** — ₹1,00,000 @ 12% for 12 months:
`r = 0.01`, `(1.01)^12 = 1.126825`, `EMI = 1,00,000 × 0.01 × 1.126825 / 0.126825 = ₹8,884.88 → ₹8,885`.
(Excel `PMT(12%/12, 12, 100000)` = 8,884.88.)

### NPER (time to repay)

```
n = −ln(1 − P·r/EMI) / ln(1+r)                 (r > 0)
n = P / EMI                                     (r = 0)
```

### RATE (annual % implied by an EMI)

Bisection on `EMI(P, r, n) − EMI` over `r ∈ (0, 1]`; returns `r·12·100`.
Monotonic in `r`, so bisection always converges.

## Fixed Deposit

Cumulative maturity (compounded `n` times a year):

```
A = P · (1 + annualRate/100/n)^(n·t)           t in years
```

**Worked example** — ₹1,00,000 @ 7.1% for 1 year, quarterly:
`(1 + 0.071/4)^4 = 1.072913 → ₹1,07,291` (SBI/HDFC publish ₹1,07,291).

* Periodic payout FD (non-cumulative): `payout = P · r / n` per period.
* Accrued interest today: `A(today) − P` using the same formula with
  `t = days held / 365`.
* Premature closure: recompute at the **reduced** rate for the actual days
  held, then subtract `penalty% × P`.

## Recurring Deposit

Quarterly-compounded, month-end instalments:

```
i = annualRate/100/4          (quarterly rate)
n = months / 3                (quarters)
M = P · ((1+i)^n − 1) / (1 − (1+i)^(−1/3))
```

Zero rate → `M = P × months`. Bank calculators publish slightly different
values depending on their deposit-date convention; the app documents this and
tests against a ₹62,000–62,450 band for ₹5,000/mo @7% for 12 months.

## Simple & compound interest

```
Simple interest   = P · r · t
Compound maturity = P · (1 + r/n)^(n·t)
```

## GST

```
Exclusive: tax = base · rate/100
Inclusive: tax = gross · rate/(100+rate)
```

**Worked example** — 18% on ₹1,000 → ₹180; on a ₹1,180 gross → ₹180.

## Inflation

```
Future cost = present · (1 + inflation/100)^years
```

₹1,00,000 today at 6% inflation is ₹1,79,085 in 10 years.

## Returns

* **CAGR** = `(end/begin)^(1/years) − 1`, reported as %.
* **Lumpsum FV** = `P · (1+r)^years`.
* **SIP FV** = `P · ((1+i)^n − 1)/i · (1+i)` with `i = r/12`, `n` months,
  due-at-start (the default; omit the `(1+i)` factor for due-at-end).
* **XIRR** — root of `Σ CF_i / (1+r)^(days_i/365) = 0`. Newton–Raphson from
  several seeds, then a bisection fallback on `(−0.9999, ∞)`.
* **IRR** — same root finder on periodic flows.

**Worked example** — invest ₹1,00,000, receive ₹1,10,000 after 365 days →
XIRR = 10.00%.

## Goals

```
Required monthly = gap · i / ((1+i)^n − 1)      i = expectedReturn/12/100
                   (gap / n when i = 0)
Inflation target = target · (1 + inflation)^years
Months to goal   = ln(1 + gap·i/monthly) / ln(1+i)
```

**Worked example** — ₹1,00,000 gap, 12% expected return, 12 months →
₹8,885/month. With 6% inflation over 5 years the target becomes ₹1,33,823.

## Net worth

```
Net worth = Σ included assets − (Σ loan outstanding + card dues + borrowed)
```

* Loan outstanding = **remaining principal** (not future interest) plus any
  accrued unpaid interest.
* Card dues = current outstanding including unbilled spend.
* Goal funds linked to an asset are excluded from assets to avoid double
  counting.

## Safe-to-spend

```
remaining = income + opening balance − spent
          − upcoming committed outflows (EMIs, card dues, reminders, bills)
          − budgeted savings
daysLeft  = days from today through the end of the financial month (inclusive)
safe/day  = max(0, remaining) / max(1, daysLeft)
```

The financial month starts on the profile's salary day (default 1 = calendar
month). `daysLeft` **includes today**: on 6 Dec in a calendar month there are
26 spending days (6–31 Dec inclusive).

## Spending forecast (estimate)

Shown on the Home hero as "At this pace, month-end spend ≈ ₹X" (roadmap B1).

```
projected = spentSoFar × daysInWindow / daysElapsed
```

- Uses the same financial-month window as safe-to-spend (profile salary day,
  default 1 = calendar month). `daysElapsed` includes today.
- Rounded to the nearest paise with integer arithmetic:
  `(spent × total + elapsed ~/ 2) ~/ elapsed`.
- Shown only when **all** of these hold:
  - `daysElapsed ≥ 5` (fewer than 5 elapsed days of data is too noisy),
  - `daysElapsed < daysInWindow` (on the last day the month is already over),
  - `spentSoFar > 0` (nothing spent yet means there is no pace to project).
- It is an estimate, never a statement of fact: the hero line uses "≈" with
  the sub-line "Estimate from N days so far", the safe-to-spend breakdown
  sheet repeats the formula and basis, and TalkBack reads
  "Spending forecast (estimate): at this pace, month-end spend is about …".
- Respects privacy mode (amount masked as `₹••••`) and ships en/hi/or strings
  (`forecast*` keys; Hindi/Odia machine-assisted, pending native review in
  `docs/TIPS_TRANSLATION_REVIEW.md`).
- No trend, seasonality, salary or committed-outflow modelling: it is pure
  linear pace on existing daily spend. Offline, no new queries on the Home
  path (computed from the summary's existing totals).

Phone checklist (pending, release mode):

- [ ] Forecast appears from the 5th day of the financial (salary-day) month
      when there is spending, and disappears on the last day of the window.
- [ ] Hidden when nothing has been spent yet; hidden in the first 4 days.
- [ ] Privacy mode masks the forecast amount (`₹••••`) until revealed.
- [ ] Switch to हिन्दी/ଓଡ଼ିଆ: the forecast line is translated and TalkBack
      announces the estimate sentence (surrounding hero labels remain English
      until B5).
- [ ] 360 dp at 200% font: the forecast line wraps cleanly inside the hero;
      the breakdown sheet scrolls and shows the formula and basis.
- [ ] Cold start and Home scrolling show no jank or extra queries; no network
      activity.

## Month recap ("What changed this month")

Home-card recap comparing category spending with the same days of the previous
financial month (roadmap B2). Pure model in
`lib/domain/models/month_recap.dart`; no forecasting or projection.

```
D          = elapsed days of the current financial month so far,
             capped by the previous financial month's length
range      = first D days of the current financial month
previous   = first D days of the previous financial month
delta(cat) = spend_now(cat) - spend_prev(cat)
```

- Uses the same salary-day financial month as safe-to-spend; both sides always
  cover the same number of days. Example: on 31 March 2026 (31 elapsed days,
  February had 28) `D = 28`: first 28 days of March vs all of February.
- A category is shown only when `|delta| >= ₹500` **and** (`prev = 0` or
  `|delta| >= 20% × prev`). At most 3 categories, largest absolute change
  first; ties sorted by category name. Categories that did not move enough
  are left out.
- The whole card is hidden when:
  - `D < 5` (fewer than 5 days to compare),
  - total spending is 0 on either side (no baseline, or nothing to recap),
  - no category clears the thresholds.
- Tone is factual, not judgemental: rows show the category, an up/down arrow
  and "₹X more" / "₹Y less"; no "overspent", "warning" or red/green verdict.
  Uncategorised spend shows as the localised "Uncategorised".
- Respects privacy mode (`₹••••` in rows and TalkBack), ships `recap*` strings
  in en/hi/or (Hindi/Odia machine-assisted, pending native review) and reads
  each row as one TalkBack sentence ("Food: ₹1,200 more than the same days
  last month").
- The optional local reminder mentioned in the roadmap is intentionally not
  included in this iteration: the Home card is the only surface, so no
  notification permission or extra noise is added. Offline, no telemetry; the
  card recomputes from transactions and categories on normal database updates.

Phone checklist (pending, release mode):

- [ ] Card appears after the 5th day of the financial month when a category
      moved by at least ₹500 (and 20% vs last month), top 3 only.
- [ ] Hidden in the first 4 days, when last month has no spending, or when no
      category moves enough.
- [ ] Basis line says the right number of days, including a custom salary day
      and a 31-day month vs February.
- [ ] Privacy mode masks all "more/less" amounts and TalkBack does not read
      the real amounts.
- [ ] Switch to हिंदी/ଓଡ଼ିଆ: card title, basis, rows and TalkBack row labels
      are translated (other Home strings may stay English until B5).
- [ ] 360 dp at 200% font: rows wrap without overflow; long category names and
      "Uncategorised" remain readable.
- [ ] No jank or extra network calls on Home; pull-to-refresh updates the card.

## UPI autopay / mandate tracker

Local tracker for UPI autopay mandates, separate from the subscription audit
and recurring-pattern detection (roadmap B6). Pure scheduling/suggestion logic
lives in `lib/domain/models/upi_mandate.dart`; stored rows live in the
additive `upi_mandates` table (schema v17) via
`UpiMandateRepository`.

```
frequency monthsPerCycle: monthly = 1, quarterly = 3,
                          half-yearly = 6, yearly = 12
cycleDate(anchor, f, k)  = anchor month + k * monthsPerCycle(f),
                           same anchor day-of-month clamped to the target
                           month length (31 Jan -> 28/29 Feb -> 31 Mar -> 30 Apr)
nextDebitOnOrAfter       = first cycleDate on or after the reference civil day;
                           the anchor itself if it is today or later
monthlyEquivalentMinor   = round(amountMinor / monthsPerCycle(f)), 0 if amount <= 0
```

- The summary's monthly equivalent and the "next debit" row use only
  **active** mandates. Paused mandates are kept in a separate list (sorted by
  merchant name); active mandates sort by next debit date, then merchant and
  id. Editing or pausing never deletes a row; deletion asks for confirmation
  and never touches imported transactions.
- **Suggestions** are review-only and come solely from existing imported
  expense transactions (`source = import`, `kind = expense`, `deletedAt` null,
  `amountMinor > 0`). A row qualifies only when the note or merchant contains
  an explicit whole-word autopay marker: `autopay`, `auto pay`/`auto-pay`/
  `autopay`, `emandate`/`e-mandate`, `mandate`, `nach`, `ecs` or
  `standing instruction`. There is **no** interval clustering, frequency
  inference or amount-history analysis, so this intentionally does not reuse
  or duplicate `RecurringDetectionService` / `SubscriptionAuditor`.
- One suggestion is shown per normalized merchant (trimmed, lowercased,
  single-spaced), using the latest matching transaction date (ties: higher
  transaction id) for its amount. Merchants already tracked (active or
  paused) or dismissed are filtered out. Suggestions are never auto-tracked:
  "Track" opens the editor prefilled (still unsaved until the user adds it)
  and marks the row "From statement"; "Dismiss" persists the normalized
  merchant in local `SharedPreferences` (`dismissed_mandate_suggestions_v1`)
  so it stays hidden across restarts until prefs are cleared.
- **Storage and privacy**: the tracker makes no network calls and stores no
  bank credentials, UPI IDs or account numbers. The `upi_mandates` table is
  local by default and is carried by the existing encrypted backup/restore
  and folder-sync snapshots like other non-`sync_*` tables; it is not part of
  the sync entity allowlist. `wipeAllData()` clears it, and sample rows are
  marked `isDemo` for demo cleanup. Privacy mode masks mandate and suggestion
  amounts as `₹••••` in visible text and TalkBack labels.
- **Localisation and accessibility**: 48 `upi*` UI strings ship in en/hi/or
  (Hindi/Odia machine-assisted, pending native review in
  `docs/TIPS_TRANSLATION_REVIEW.md`). Active/paused cards and suggestions
  expose full TalkBack labels (amounts masked in privacy mode) and
  merchant-qualified actions ("Pause Airtel", "Edit Airtel", "Track Zomato",
  "Dismiss Zomato"). Selection haptics are used on actions and the editor
  sheet honours `AppMotion.sheet` reduce-motion. Entry point: Settings →
  Automation → "UPI autopay".

Phone checklist (pending, release mode):

- [ ] Settings → Automation → "UPI autopay" opens the tracker; empty state
      shows only when there are no tracked or suggested mandates.
- [ ] Manual add: blank merchant is rejected; amount is optional; frequency
      and anchor date save; the row appears under Active with the right next
      debit date; a month-end anchor (31 Jan) clamps in February and returns
      to 31 March.
- [ ] Import a statement row whose note contains an explicit word such as
      `AUTOPAY`/`NACH`/`mandate`; it appears under suggestions. Rows without
      an explicit word do not. Track opens prefilled and saves as "From
      statement"; Dismiss hides the suggestion after restarting the app.
- [ ] Pause/resume moves the row between sections and updates the summary's
      active count, monthly equivalent and next debit; edit updates fields;
      delete asks for confirmation and leaves imported transactions intact.
- [ ] Privacy mode masks mandate and suggestion amounts in both text and
      TalkBack; no real amount is read aloud.
- [ ] Switch to हिंदी/ଓଡ଼ିଆ: tracker title, summary, suggestions, cards, editor
      and dialogs are translated (system date picker/date formatting may stay
      English until B5); TalkBack reads card and action labels sensibly.
- [ ] 360 dp at 200% font: summary, suggestion cards, mandate cards and the
      editor sheet scroll/wrap without overflow.
- [ ] No network activity; adding/editing/pausing a mandate survives restart
      and appears in an encrypted backup/restore.

## Bill calendar month view

Read-only month grid of unpaid EMIs, unpaid card bills and active reminders
(roadmap B3). Sources are existing tables; the model in
`lib/domain/models/bill_calendar.dart` is pure grouping/sorting, and
`billCalendarProvider` in
`lib/features/reminders/bill_calendar_providers.dart` builds the rows.

```
EMI       = loan_installments where loan.deletedAt IS NULL
            AND installment.status != paid
            -> due date = installment.dueDate, amount = installment.emiMinor
Card bill = card_statements where isPaid = false
            AND totalDueMinor - paidAmountMinor > 0
            -> due date = statement.dueDate, amount = totalDue - paid so far
Reminder  = reminders where isActive AND NOT isDone
            AND linkType NOT IN ('loan', 'card')
            -> due date = reminder.dueDate, amount = reminder.amountMinor
               (0 is allowed and shows no amount)
```

- No double counting: a reminder linked to a loan or card is skipped because
  the unpaid EMI / card statement row already covers that date. This is the
  same rule as the Home safe-to-spend "committed outflows" calculation.
- Card statements are refreshed with the existing idempotent
  `CardRepository.refreshStatements` before reading (derived rows only; no
  user-entered row is modified, and no schema migration is involved).
- Rows are grouped by `yyyy-MM-dd` date key. Entries on the same day are
  ordered EMI -> card bill -> reminder, then by title, so a day list is stable.
- The grid is Monday-first and uses the device calendar month. Selecting a day
  lists only that day's entries. A day or row is marked "Overdue" only when
  its date is before today and the entry is still unpaid.
- The screen is read-only: no add, edit, mark-paid or delete actions. Entry
  points are the calendar button in Home's "Upcoming" strip and the "Bill
  calendar" item in the Reminders "More" menu.
- Privacy mode masks every displayed amount (`₹••••`) in rows and in TalkBack.
  The provider is local-only: no network, no telemetry; it recomputes on
  database updates to loans, installments, cards, statements, reminders and
  transactions.
- Localisation uses 15 `bill*` keys in en/hi/or (Hindi/Odia machine-assisted,
  pending native review in `docs/TIPS_TRANSLATION_REVIEW.md`). Date and
  weekday labels reuse the shared `AppDate` formatter, which is English until
  the wider localisation pass (B5).

Phone checklist (pending, release mode):

- [ ] From Home, tap the calendar icon in the Upcoming strip (and in the
      Reminders "More" menu): the bill calendar opens on the current month
      with today selected.
- [ ] An unpaid EMI, an unpaid card statement balance and a standalone
      reminder appear on their due dates; paid EMIs, paid statements and
      paused/done reminders do not.
- [ ] A reminder linked to a loan or card does not appear twice on the same
      day.
- [ ] Select a day with dues, a day without dues, and move to a month with no
      dues: each state shows the right message; returning to the current month
      selects today again.
- [ ] Past unpaid days and rows are marked "Overdue"; amounts are masked in
      privacy mode in both text and TalkBack.
- [ ] Switch to हिंदी/ଓଡ଼ିଆ: title, intro, month arrows, day/row labels and
      empty states are translated (grid date names remain English until B5);
      TalkBack reads each day cell and bill row as one phrase and does not
      read masked amounts.
- [ ] 360 dp at 200% font: the grid and rows do not overflow; long bill
      titles remain readable.
- [ ] No network activity; adding or paying a bill updates the calendar when
      you return to it.

## Weekly round-up reminder

Optional opt-in weekly prompt ("set aside ₹X this week"), roadmap B7. The
planner math is the existing `RoundUpPlan` in
`lib/domain/models/roundup_plan.dart`; scheduling math is
`RoundUpReminder` in `lib/domain/models/roundup_reminder.dart`; the app wiring
is `syncRoundUpReminder()` in `lib/features/goals/roundup_providers.dart` and
the Android scheduler in `lib/features/reminders/reminder_notifications.dart`.

```
Week window = Monday 00:00 (local) .. next Monday 00:00 (exclusive)
Spare change = Σ over this week's expenses: (step − (amount mod step)) mod step
               (amounts <= 0 ignored; step ∈ {₹10, ₹20, ₹50}, default ₹10)
Next prompt = next Monday 09:00 local strictly after now
              (Monday before 09:00 -> today 09:00;
               Monday at/after 09:00 -> next Monday 09:00)
```

- The weekly amount is computed only from the current Monday–Sunday window,
  the same round-up formula as the monthly planner card, using the saved step.
  The saved step is validated against `allowedStepsMinor` (₹10/₹20/₹50),
  falling back to ₹10 when missing or invalid.
- The prompt is **off by default**. The switch on the Goals round-up card asks
  for notification permission when needed; if permission is denied the switch
  stays off and a short snackbar explains why. The choice is stored in
  SharedPreferences (`roundup.reminder.enabled.v1`) and does not leave the
  device.
- **No automatic debits, no network, no money movement.** The notification
  only reminds the user; nothing is transferred to a goal or anywhere else.
- Scheduling uses one dedicated local notification (`roundup_reminders`
  channel, id `990000000`) repeating weekly on Monday 09:00 via
  `matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime`. Exact alarm
  is used when already allowed by the app's reminder flow, otherwise inexact;
  if exact scheduling is revoked between the check and the call it retries
  inexact. Cancel is called when the switch is turned off, when there is no
  spare change for the current week, or when notifications are disabled.
- The notification body is static once posted, so the app reconciles it with
  the current week's spare change on app start, when the round-up card opens
  with the reminder on, when this week's transactions change while the card is
  open, when the step changes, and when privacy mode or language changes. The
  amount can therefore be up to one app-open stale until the next week's sync,
  and a week with no spare change cancels the pending prompt.
- Privacy mode masks the amount as `₹••••` and posts with private visibility;
  the channel/notification copy is localised in English, Hindi and Odia
  (machine-assisted drafts pending native review).
