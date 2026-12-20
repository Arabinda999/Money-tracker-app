# Dhan Diary Money Tips — Guide

The Home screen shows a rotating, multilingual money tip. Tips are original,
one-sentence, practical micro-lessons written for Indian / Odia households.
This guide explains the catalog format, rotation engine, context rules and how
to add tips safely.

## Files

| Path | Purpose |
| --- | --- |
| `assets/tips/tips_v1.json` | Versioned catalog bundled with the app |
| `lib/features/tips/tips_models.dart` | Catalog + tip model and JSON parser |
| `lib/features/tips/tips_rotation.dart` | Persisted shuffle-bag rotation engine |
| `lib/features/tips/tip_context.dart` | Transparent context-rule layer |
| `lib/features/tips/tips_controller.dart` | Riverpod state, prefs persistence |
| `lib/features/tips/tip_card.dart` | Fixed-height card, settings sheet |
| `lib/features/tips/tip_share.dart` | Clean share-as-image card |
| `test/tips_catalog_test.dart` | Automated catalog quality gates |
| `test/tips_rotation_test.dart` | Shuffle-bag / context-window properties |
| `test/tip_context_test.dart` | Context rules with a fake IST clock |
| `test/tip_card_test.dart` | Card, settings, l10n, a11y, RTL-safe layouts |

## Catalog format (`assets/tips/tips_v1.json`)

Top-level object:

- `version` — integer, currently `1` (file is `tips_v1.json`).
- `locale_note` — reminder that `hi` / `or` are machine-assisted until native
  review (see `docs/TIPS_TRANSLATION_REVIEW.md`).
- `categories` — map of `categoryId` → `{icon, label_en, label_hi, label_or}`.
  `icon` is a key mapped in `lib/features/tips/tip_icons.dart`.
- `tips` — flat array of tip objects:

```json
{
  "id": "bud01",
  "category": "budgeting",
  "tags": ["budget", "plan"],
  "text_en": "Give every rupee a plan before the month starts, including a small line for fun.",
  "text_hi": "…",
  "text_or": "…",
  "action": {
    "type": "budget",
    "label_en": "Set a budget",
    "label_hi": "…",
    "label_or": "…"
  },
  "condition": "budget_over_80",
  "verify_by": "2027-03-31"
}
```

- `id` — unique, stable; never reuse a retired id.
- `category` — must exist in `categories`.
- `tags` — non-empty list of lowercase keywords.
- `text_en` / `text_hi` / `text_or` — every tip must have all three.
  English is ≤ 110 characters, one sentence ending in `.`, `?`, `!` or `।`.
  Hindi and Odia are ≤ 140 characters and must differ from English.
- `action` (optional) — deep link button. `type` is one of `budget` (Budgets
  tab), `loans` (Loans tab), `assets` (Wealth Hub tab), `reports` (Reports
  tab), `transactions` (History tab), `reminder` (Reminders screen), or
  `quick_add` (Quick Entry sheet). Labels in all three languages, ≤ 32 chars.
- `condition` (optional) — marks a **contextual** tip. One of `emi_due`,
  `budget_over_80`, `no_entries_today`, `first_week`, `salary_day`,
  `festival_season`, `streak_milestone`. Contextual tips live in the default
  pool (no `verify_by`) and appear only when their rule is active, never more
  than once in every 3 picks.
- `verify_by` (optional) — ISO date (`YYYY-MM-DD`). **Any numeric or legal
  fact** (rates, limits, percentages, section numbers, regulator rules) must
  carry `verify_by` and is then excluded from the default rotation pool until
  a human re-verifies and updates the text. Do not put unverified numbers in a
  default-pool tip.

## Categories (20)

`saving_habits`, `budgeting`, `daily_spending`, `debt_emis`, `credit_cards`,
`emergency_fund`, `investing_basics`, `gold_fd`, `upi_safety`,
`festival_seasonal`, `family_money`, `goals`, `small_wins`, `app_howto`,
`insurance_basics`, `tax_basics`, `odisha_india`, `money_facts`,
`salary_income`, `shopping_smart`.

Each category ships with at least 12 default-pool tips (240+ total) plus
optional flagged facts. Tips are educational, never advice on specific
stocks/funds, never guaranteed-return claims, and never shame the user.

## Style guide

1. One idea per tip, one sentence, active voice, everyday words.
2. Say what to *do*, not just what to avoid; keep it kind and non-judgmental.
3. Use Indian context naturally (₹, UPI, EMI, SIP, haat, festival, monsoon).
   No stock picks, no "guaranteed returns", no "risk-free", no "get rich".
4. No digits, `%`, `₹`, lakh/crore amounts or legal citations in the default
   pool — flag those with `verify_by` instead.
5. Hindi: simple, respectful "आप" form. Odia: standard Odia script; keep
   English acronyms (UPI, EMI, SIP, OTP) only where commonly used locally.
6. Machine translations are welcome as a starting point but must stay flagged
   in `docs/TIPS_TRANSLATION_REVIEW.md` until a native speaker reviews them.
7. Avoid duplicate or near-duplicate sentences (the quality gate rejects
   Jaccard word overlap ≥ 0.55 among default tips).

## Rotation: persisted shuffle bag

- **Bag** — a shuffled list of ids persisted in `tips.bag.v1`. Each regular
  draw pops the front; a tip never repeats until every eligible regular tip
  in the enabled categories has been shown.
- **History** — the last 60 ids (`tips.history`). Regular and contextual
  picks both skip ids in history, so no repeat occurs within 60 picks whenever
  the eligible pool is larger than 60. Small filtered pools (for example one
  category with ~12 tips) fall back to reusing the oldest tips only after the
  whole pool has been shown, and still never repeat consecutively.
- **Never consecutive** — the current tip id is excluded from draws.
- **Context window** — `tips.contextFlags` stores whether the previous two
  picks were contextual. A contextual tip is allowed only when neither was,
  which enforces **at most 1 contextual tip in any 3 consecutive picks**.
- **State is persisted** in SharedPreferences (`tips.current`,
  `tips.lastShownAt`, `tips.firstSeenAt`, plus operator settings
  `tips.enabled`, `tips.categories`, `tips.lang`, `tips.favorites`), so a
  restart continues the same cycle.
- **Triggers**: cold app open (one new tip per app session), app resume or
  periodic timer after 4 hours open, pull-to-refresh on Home, tapping the
  card, or the "Next tip" button.
- **Motion**: 180 ms cross-fade, replaced by no animation when the OS
  reduce-motion setting (`MediaQuery.disableAnimations`) is on.

## Context rules (transparent, ≤ 1 of every 3 tips)

| Condition | Active when | Precedence |
| --- | --- | --- |
| `emi_due` | Active loan next EMI or card open bill is due within 3 days (IST) or overdue | 1 |
| `budget_over_80` | A budget is set and this financial month's spend is > 80% of it | 2 |
| `salary_day` | Today's IST day equals the profile `incomeDay` (clamped to month end) | 3 |
| `first_week` | Within 7 days of first setting `tips.firstSeenAt` | 4 |
| `festival_season` | IST month is October, November or June (`kTipFestivalMonths`) | 5 |
| `no_entries_today` | No non-deleted transaction exists for today's IST date | 6 |
| `streak_milestone` | Consecutive logging days ending today/yesterday is 7, 14, 30, 50 or 100 | 7 |

When several conditions are active the highest-precedence one with an
eligible, enabled, non-recent contextual tip wins. Contextual tips show a
"For you now" chip so the personalization is visible. If the category is
disabled or the condition is inactive, the tip is simply never picked.

## UI behaviour

- Fixed-height card (grows with clamped text scale) with category icon and
  label, the tip text, optional action button, bookmark, share, settings and
  "Next tip". It caps text scaling at 1.35× inside the card so 200% font at
  360 dp stays inside the fixed height; the body ellipsizes at 3 lines.
- **Placement**: the card sits on Home directly below the quick-tools row and
  above the dashboard (not at the very bottom), so it mounts on the first
  frame — cold-open rotation and the 4-hour timer run even when the rest of
  Home is below the fold. Home's top bar is a pinned translucent `SliverAppBar`
  that respects the status-bar inset, so the card and header never sit under
  the clock.
- TalkBack: the body is a button labelled with category + full tip text and
  the hint "Double tap for the next tip"; icon buttons and the action carry
  their own labels.
- Bookmark persists in `tips.favorites`.
- Share renders `TipShareCard` off-screen into a clean 360 dp PNG (no
  buttons or app chrome) and opens the system share sheet.
- Subtle settings (tune icon on the card and `Settings → Money tips`): on/off
  switch, tip language (App language / English / हिन्दी / ଓଡ଼ିଆ), and
  category filter chips (at least one stays on).

## How to add a tip

1. Pick a category and a fresh id (`<category prefix><two digits>`).
2. Write the English sentence (≤ 110 chars), then Hindi and Odia versions.
3. Add an `action` only if a real in-app destination exists; label it in all
   three languages.
4. If the sentence states any number, rate, limit, date or legal rule, add
   `verify_by` with a near-future ISO date.
5. Run the tooling and gates:

```powershell
node tools/check_tips.js   # optional quick summary (not required at runtime)
flutter test test/tips_catalog_test.dart test/tips_rotation_test.dart test/tip_context_test.dart test/tip_card_test.dart
flutter analyze lib/features/tips
```

6. Record any new machine-assisted translations in
   `docs/TIPS_TRANSLATION_REVIEW.md`.

## 12 example tips

| Category | Tip |
| --- | --- |
| Saving habits | Pay yourself first: move a small slice of income to savings the day it arrives. |
| Budgeting | Give every rupee a plan before the month starts, including a small line for fun. |
| Daily spending | Log an expense right after paying, while the amount and reason are fresh. |
| Debt & EMIs | Know your total monthly EMI outflow; it tells you how much room you really have. |
| Credit cards | Pay the full statement balance each month so interest never starts on purchases. |
| Emergency fund | Build an emergency fund before chasing higher returns; it protects every other plan. |
| Investing basics | Learn the difference between saving and investing before putting money in either. |
| Gold, FD & RD | Buy gold jewellery for wearing, not as a short-term investment; making charges hurt resale. |
| UPI & scam safety | Never share your UPI PIN or OTP to receive money; receiving needs no PIN. |
| Family money | Hold a short monthly money chat at home; ten minutes prevents many misunderstandings. |
| Goals | Give every goal a name, a price and a date; vague wishes rarely get funded. |
| Small wins | A single tracked expense is already a win; consistency grows from there. |
