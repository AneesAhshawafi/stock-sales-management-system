# ADR-003: Stock & Cashbox Ledger Rules, Opening Balances, Reversals & Local Users

- **Status:** Accepted
- **Date:** 2026-12-04

## Context

`docs/database_analysis.md` and `docs/ui_ux_specification.md` require derived balances from immutable ledger entries, non-negative stock and cash balances, documented reversals instead of deletions, low-stock alerts on Home, single opening balances, and per-user sales attribution in daily reports. Several edge cases (opening balance omission, reversal linkage, sale-to-stock linkage, and local user management) require explicit resolution.

## Decision

1. **`stock_movements` Schema & Sale Linkage**
   - `stock_movements.movement_type` supports: `'opening' | 'receipt' | 'issue' | 'sale' | 'correction'`.
   - `stock_movements` includes an optional `sale_id` (`INTEGER`, `UNIQUE` when non-null, FK -> `sales(id)`) linking each posted sale's automated stock deduction directly to the originating invoice.

2. **Explicit Direction & Documented Reversals**
   - Both `stock_movements` and `cash_transactions` include:
     - `direction` (`TEXT NOT NULL CHECK (direction IN ('in', 'out'))`).
     - `reversed_id` (`INTEGER` nullable self-referential FK -> original row `id`, `UNIQUE` when non-null where one-to-one reversal applies).
   - Posted records (`status = 'posted'`) are **never deleted or edited in place**. Corrections are recorded atomically as compensating `'correction'` entries referencing the original record via `reversed_id` and marking the original row `'reversed'`, while still enforcing non-negative resulting stock and cashbox balances.

3. **Low-Stock Thresholds on Products**
   - `products` adds a nullable `low_stock_threshold` (`INTEGER`, scaled x1000 matching `ScaledQuantity`, `CHECK (low_stock_threshold IS NULL OR low_stock_threshold >= 0)`).
   - When configured, the Home and Stock screens surface low-stock alerts whenever a product's derived balance is at or below its threshold.

4. **Single Opening Balance & Zero-Adoption Rule**
   - A product may have **at most one** `'opening'` stock movement; the Cashbox may have **at most one** `'opening'` cash transaction (enforced via partial unique index / transactional check).
   - **Zero-Adoption on First Operation:**
     - If a stock `receipt` is attempted for a product that has no `'opening'` record yet, the UI notifies and asks the user to confirm that `0` will be adopted as its single opening balance; upon confirmation, an `'opening'` movement of `0` is recorded atomically before/with the receipt so an opening balance cannot be inserted retroactively later.
     - Similarly, if Cashbox has no `'opening'` transaction yet and the user attempts a first cash operation (such as posting a sale, expense, or bank deposit), after user notice/confirmation, `0` is adopted and recorded as the single Cashbox `'opening'` transaction so opening cannot be added later.
   - **Database Sign Constraints (`CHECK`):**
     - `'opening'` allows `>= 0` (stock quantity `>= 0`, cash amount `>= 0`) to support explicit zero-adoption.
     - All operational types (`'receipt'`, `'issue'`, `'sale'` for stock; `'sale'`, `'expense'`, `'bank_deposit'` for cashbox; and `'correction'` entries) strictly require quantity/amount `> 0`.

5. **Local User Switcher / Manager (No Auth or Roles)**
   - Settings provides a local user switcher and manager backed by the `users` table (`id`, `display_name`, `is_active`), with **no passwords, PINs, or role-based permissions**.
   - Every posted movement, sale, and cash transaction records `created_by -> users(id)` of the active local user.
   - Daily stock movement reports group sale quantities by product and user, displaying `مبيعات (اسم المستخدم)`.

## Consequences

- Every balance change has an unambiguous sign (`direction`) and full audit lineage (`reversed_id`, `sale_id`, `created_by`).
- Opening balances cannot be backdated or duplicated after real activity begins.
- Zero-amount opening balances are clearly distinguished from invalid zero-quantity receipts/expenses/sales at the database constraint level.
