# ADR-002: Integer Money (`YER`), Scaled Quantities & Invoice Rules

- **Status:** Accepted
- **Date:** 2026-12-04

## Context

Floating-point (`REAL` / `double`) arithmetic introduces rounding and accumulation errors in financial balances, invoice totals, and fractional stock quantities. Additionally, product catalog prices may change over time without invalidating historical invoices, and concurrent or rapid invoice creation requires deterministic unique numbering.

## Decision

1. **Money Representation (`YER`)**
   - Currency is Yemeni Rial (`YER`).
   - `Money` is modeled in `domain/` as a value object wrapping an integer minor amount where `1 minor = 1 YER`.
   - SQLite stores all monetary amounts (`selling_price_minor`, `unit_price_minor`, `line_total_minor`, `total_minor`, `amount_minor`, `balance_before_minor`, `balance_after_minor`) strictly as `INTEGER` — **zero `REAL` columns** and no floating-point monetary arithmetic.

2. **Quantity Representation (`ScaledQuantity`)**
   - Quantities (e.g., `1.250` kg or `3` units) are modeled via `ScaledQuantity` wrapping an `int` scaled by `1000` (supporting up to 3 decimal places).
   - SQLite stores all quantity columns (`quantity`, `low_stock_threshold`) strictly as `INTEGER` scaled by `1000` — **zero `REAL` columns**.
   - Line totals (`line_total_minor`) are computed deterministically from scaled integer quantities and integer `unit_price_minor` without IEEE-754 floating-point drift.

3. **Editable Unit Price & Historical Price Snapshot**
   - During invoice creation, each `saleable` line item pre-fills `unit_price_minor` from `products.selling_price_minor` when available, and **remains editable** by the operator before posting.
   - A valid positive `unit_price_minor` is required for every line prior to posting (even if the product catalog entry has a `NULL` default selling price).
   - Posted `sale_lines` store `unit_price_minor` and `line_total_minor` as an immutable historical snapshot; updating `products.selling_price_minor` later never alters existing invoices.

4. **Sequential Invoice Numbering**
   - Invoice numbers follow the format `INV-YYYYMMDD-0001`, where `YYYYMMDD` is the invoice's local occurrence date and `0001` is a 4-digit zero-padded daily sequence (expanding naturally past 4 digits if > 9999 invoices occur on one day).
   - Invoice numbers are allocated and persisted (`UNIQUE` constraint on `sales.invoice_number`) **inside the atomic SQLite transaction** when posting the invoice to prevent duplicates or gaps caused by abandoned drafts.

## Consequences

- Exact arithmetic across all stock balances, cashbox balances, and PDF reports.
- Historical invoices remain reproducible and auditable regardless of catalog price changes.
- Daily invoice numbering requires transaction-scoped sequence generation tied to the invoice's local date.
