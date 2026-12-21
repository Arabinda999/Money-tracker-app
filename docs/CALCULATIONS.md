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
