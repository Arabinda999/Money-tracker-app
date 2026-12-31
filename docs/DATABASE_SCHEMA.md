# Database Schema (Drift/SQLite, schemaVersion = 18)

Conventions:
- Money = **int minor units (paise)**.
- Dates = text `dateKey` "yyyy-MM-dd" (device-local/IST); timestamps = epoch millis.
- Transactions use soft delete (`deletedAt`) so undo is instant.
- Enums stored as int (index order is stable; only append).
- `isDemo` marks sample rows inserted by the demo-data toggle. Cleanup only ever
  deletes `isDemo = true` rows and detaches real history that points at them.

| Table | Key columns | Notes |
|---|---|---|
| profiles | name, monthlyIncomeMinor, incomeDay, currency | single row; incomeDay = salary day 1–31 |
| accounts | name, type(cash/bank/upi/wallet/card/other), openingBalanceMinor, emoji, color, sortOrder, isDemo | current balance = opening ± posted txns (computed, reconciliation-friendly) |
| categories | name, kind(expense/income), emoji, color, parentId, sortOrder, keywords | keywords power smart category suggestion; parentId = sub-category |
| transactions | kind(expense/income/transfer), amountMinor, categoryId, accountId, toAccountId, dateKey, occurredAt, note, merchant, currency, fxRate, cardId, loanId, goalId, recurringRuleId, source, isDemo | indexes `idx_tx_date`, `idx_tx_account`, `idx_tx_category` |
| tags / transaction_tags | name+color / (transactionId, tagId) PK | many-to-many |
| attachments | transactionId?, loanId?, goalId?, filePath, kind | receipts/bills (files in app documents dir) |
| budgets | categoryId? (null=overall), amountMinor, rollover, isActive, isDemo | monthly by default; envelope templates generated as rows |
| recurring_rules | kind, amountMinor, category/account, freq(daily/weekly/monthly/yearly), intervalN, weekday/dayOfMonth, startDate, endDate, nextRun, lastRun, autoPost | rent/SIP/EMI/salary |
| loans | name(lender), type(home/personal/vehicle/education/gold/friend/other), principalMinor, annualRatePct, rateKind(reducing/flat), tenureMonths, emiMinor, startDate, dueDay, accountId, status, isDemo | | |
| loan_installments | loanId, seq, dueDate, emiMinor, principalPart, interestPart, extraPaidMinor, status(upcoming/due/paid/partial/skipped), paidOn, isDemo | full amortization schedule |
| credit_cards | nickname, bank, last4 (never full number/CVV), limitMinor, statementDay, dueDay, annualRatePct, annualFeeMinor, feeRenewalDate, accountId, isDemo | |
| card_statements | cardId, cycleStart/End, statementDate, dueDate, totalDueMinor, minDueMinor, isPaid, paidAmountMinor, paidOn, isDemo | **unique** `idx_cardstmt_cycle (card_id, cycle_start)` makes bill materialization idempotent |
| reminders | title, kind(loanEmi/cardDue/cardStatement/rent/bill/subscription/insurance/sip/custom), linkType+linkId, amountMinor, dueDate, dueTime "HH:mm", leads "7,3,1,0", repeat(once/monthly/untilPaid), isActive, isDone, lastFiredAt, snoozeUntil, createdAt, anchorDay, isDemo | exact-alarm scheduling; `anchorDay` keeps the picked day-of-month so February clamping never permanently shifts a monthly bill |
| goals / goal_contributions | target, deadline, emoji / goalId, amountMinor, dateKey, transactionId? | savings goals |
| person_ledger / person_ledger_entries | personName, direction(lent/borrowed), amountMinor, dueDate / partial repayments | "money I lent/borrowed" (deferred) |
| bill_splits / bill_split_members | title, dateKey, totalMinor, note, payerAccountId, owedMinor, isSettled / splitId, name, shareMinor, isPaid, paidOn, netOwedMinor, isSettled | offline shared-expense ledger (B8, v2.4.0). `owedMinor` = outstanding unpaid shares on the split; member `netOwedMinor` = `-shareMinor` while unpaid and `0` once settled. `.dhanShare` exports are encrypted PBKDF2/AES-GCM files, not stored in the DB |
| net_worth_snapshots | dateKey (unique), assetsMinor, liabilitiesMinor | monthly trend |
| gold_holdings | dateKey, purity, grams, purchasePricePerGramMinor, makingChargesMinor, accountId, isSold, soldDateKey, soldPricePerGramMinor, isDemo | `idx_gold_sold_created (isSold, createdAt)`; value = grams × rate(purity) − making charges if sold |
| loan_prepayments | loanId, dateKey, amountMinor, chargesMinor, gstMinor, mode, note, isDemo | immutable prepayment/foreclosure audit trail |
| assets | name, type, investedMinor, currentValueMinor, startDateKey, maturityDateKey, annualRatePct, compounding, payout, monthlyInstallmentMinor, tenureMonths, units, notes, photoPath, accountId, reminderEnabled, includeInNetWorth, isArchived, isDemo | generic Wealth Hub holding; linked by goals.linkedAssetId and attachments.assetId |
| upi_mandates | merchant, amountMinor, frequency(monthly/quarterly/halfYearly/yearly), anchorDateKey, note, isActive, isFromStatement, isDemo, createdAt, updatedAt | Roadmap B6 local autopay tracker (no UPI IDs/credentials); anchor day-of-month is preserved across month-end clamping |
| sync_records / sync_outbox / sync_kv / sync_conflicts / sync_devices / sync_snapshots | sync metadata (entity/uuid/hash/version, durable outbox queue, kv cursor, conflict rows, devices, snapshot catalogue) | encrypted folder sync/backup metadata only; additive, money tables keep their integer primary keys |
| prefs | key/value | data-attached settings (travel with backup) |

## Migration history

| Version | Change |
|---|---|
| v2 | `transactions.isDemo` |
| v3 | `budgets.isDemo` |
| v4 | `loans.isDemo`, `loan_installments.isDemo` |
| v5 | `accounts.isDemo`, `credit_cards.isDemo`, `card_statements.isDemo`, unique `idx_cardstmt_cycle` |
| v6 | `reminders.anchor_day` (backfilled from `due_date`), `reminders.is_demo` |
| v7 | `gold_holdings` table |
| v9 | `idx_gold_sold_created` index on `gold_holdings (is_sold, created_at)` |
| v10 | `loan_prepayments` table |
| v11 | `loans.upfront_charges_minor`, `upfront_gst_minor`, `foreclosure_charges_pct`, `min_prepay_minor` |
| v12 | `assets` table; `goals.expected_return_pct`, `inflation_pct`, `planned_monthly_minor`, `is_paused`, `priority`, `achieved_at`, `linked_asset_id`; `profiles` profile fields (nickname, tagline, dob, occupation, city, phone, email, risk_profile, emergency_fund_months, savings_target_pct, dependents, business_mode, avatar_emoji, avatar_color_value, updated_at) |
| v13 | repair non-ISO `transactions.date_key` from `occurred_at` (idempotent, no rows deleted) |
| v14 | `attachments.asset_id`, `label`, `mime_type`, `byte_size` (column-checked, additive) |
| v15 | `sync_records`, `sync_outbox`, `sync_kv`, `sync_conflicts`, `sync_devices`, `sync_snapshots` tables |
| v16 | `loans.deleted_at` soft-delete tombstone (column-checked, additive) |
| v17 | `upi_mandates` table for the UPI autopay / mandate tracker (table-checked, additive; no existing rows touched) |
| v18 | Shared-expense B8 columns (column-checked, additive, defaults preserve existing rows): `bill_splits.owed_minor`, `bill_splits.is_settled`; `bill_split_members.net_owed_minor`, `bill_split_members.is_settled` |

The Drift-generated schema is in `lib/data/db/app_database.g.dart`.

Encryption status: the database is **plain SQLite**, stored inside the app's
private sandbox (`getApplicationSupportDirectory()`), not encrypted at rest.
`sqlcipher_flutter_libs` is EOL and only bundles plain `libsqlite3.so`, so the
former `PRAGMA key` calls were silent no-ops; they were removed in v1.0.2
because they also ran a platform channel on drift's background isolate and
froze startup. Encrypted backups (`.ambackup`, PBKDF2 + AES-256-GCM) remain the
supported way to move data off-device. A real SQLCipher migration would need a
supported cipher library and a one-time re-encrypt before shipping.
