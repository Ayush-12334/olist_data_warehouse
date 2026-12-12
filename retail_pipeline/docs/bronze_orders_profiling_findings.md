# Olist `bronze.orders`: Data Profiling Report
 
| | |
|---|---|
| **Layer** | Bronze |
| **Table** | `bronze.orders` |
| **Dataset** | Olist Brazilian E-Commerce |
| **Database** | PostgreSQL |
| **Status** | Profiling completed and signed off |
 
Related files: `bronze_orders_profiling.sql` (all profiling queries) and `silver_orders_load_and_validate.sql` (Silver table, load and validation procedures).
 
---
 
## 1. Objective
 
Understand the structure and quality of `bronze.orders`, verify identifiers, statuses and timestamps, check that the order lifecycle is chronologically consistent, and define how the Silver layer handles each issue.
 
### Principles
 
- Bronze values are never deleted or corrected.
- Missing timestamps stay NULL; no replacement dates are invented.
- Inconsistencies are flagged in Silver, not corrected.
- Causes are hypotheses unless the data proves them.
 
---
 
## 2. Approach
 
All columns are stored as TEXT in Bronze, so every check is text-safe.
 
| Technique | Purpose |
|---|---|
| `IS NULL`, `TRIM(col) = ''`, `col <> TRIM(col)` | Missing values, empty strings, stray spaces |
| Regular expression `^[0-9]{4}-...$` | Expected `YYYY-MM-DD HH:MM:SS` pattern |
| `pg_input_is_valid(TRIM(col), 'timestamp')` | Validity test before casting |
| `GROUP BY ... HAVING COUNT(*) > 1` | Duplicates |
| `COUNT(*) FILTER`, `CASE` flags | Conditional counts and anomaly overlap |
| `LEFT JOIN ... WHERE parent IS NULL` | Cross-table checks |
| `CROSS JOIN LATERAL (VALUES ...)` | Profile all five timestamp columns in one query |
 
---
 
## 3. Table Overview
 
| Metric | Result |
|---|---:|
| Total orders | 99,441 |
| Distinct `order_id` | 99,441 (no duplicates) |
| Order statuses | 8 |
| Orders with item rows in `bronze.order_items` | 98,666 |
| Orders without item rows | 775 |
 
The total is the sum of the status distribution (section 5).
 
---
 
## 4. Identifier Findings
 
### `order_id`
- No leading or trailing spaces, no NULLs, no duplicates.
 
### `customer_id`
- No leading or trailing spaces, no NULLs, no empty strings, no duplicates.
- Every `customer_id` exists in `bronze.customers` (0 unmatched rows).
 
---
 
## 5. Order Status
 
**Checks:** NULLs, empty strings, spaces, distinct statuses, unexpected values, uppercase values, non-alphabetic characters, statuses with fewer than 10 records.
 
**Result:** all tests passed. Only the eight expected statuses are present.
 
| Status | Orders | % |
|---|---:|---:|
| delivered | 96,478 | 97.02 |
| shipped | 1,107 | 1.11 |
| canceled | 625 | 0.63 |
| unavailable | 609 | 0.61 |
| invoiced | 314 | 0.32 |
| processing | 301 | 0.30 |
| created | 5 | 0.01 |
| approved | 2 | 0.00 |
| **Total** | **99,441** | **100** |
 
**Silver treatment:** trim and convert to lowercase. Statuses with fewer than 10 records (`created`, `approved`) are valid lifecycle states, not errors.
 
---
 
## 6. Timestamp Profiling
 
All five timestamp columns were profiled in a single query.
 
| Column | NULL | Empty | Padded | Bad pattern | Invalid | Earliest | Latest |
|---|---:|---:|---:|---:|---:|---|---|
| `order_purchase_timestamp` | 0 | 0 | 0 | 0 | 0 | 2016-09-04 21:15:19 | 2018-10-17 17:30:18 |
| `order_approved_at` | 160 | 0 | 0 | 0 | 0 | 2016-09-15 12:16:38 | 2018-09-03 17:40:06 |
| `order_delivered_carrier_date` | 1,783 | 0 | 0 | 0 | 0 | 2016-10-08 10:34:01 | 2018-09-11 19:48:28 |
| `order_delivered_customer_date` | 2,965 | 0 | 0 | 0 | 0 | 2016-10-11 13:46:32 | 2018-10-17 13:22:46 |
| `order_estimated_delivery_date` | 0 | 0 | 0 | 0 | 0 | 2016-09-30 00:00:00 | 2018-11-12 00:00:00 |
 
Every non-NULL value is well formed and a valid timestamp, so the Silver cast cannot fail on format. The estimated delivery date is stored at midnight (date-level precision).
 
### 6.1 Missing values by status
 
**`order_approved_at`: 160 NULLs**
 
| Status | NULLs |
|---|---:|
| canceled | 141 |
| delivered | 14 |
| created | 5 |
| **Total** | **160** |
 
**`order_delivered_carrier_date`: 1,783 NULLs**
 
| Status | NULLs |
|---|---:|
| unavailable | 609 |
| canceled | 550 |
| invoiced | 314 |
| processing | 301 |
| created, approved, delivered combined | 9 |
| **Total** | **1,783** |
 
**`order_delivered_customer_date`: 2,965 NULLs**
 
| Status | NULLs |
|---|---:|
| shipped | 1,107 |
| canceled | 619 |
| unavailable | 609 |
| invoiced | 314 |
| processing | 301 |
| delivered | 8 |
| created | 5 |
| approved | 2 |
| **Total** | **2,965** |
 
**Interpretation**
- Most missing values are expected: an order that is canceled, unavailable or still in progress has not reached the later lifecycle events.
- The suspicious cases are delivered orders with a missing timestamp: **14** without approval, **2** without carrier date, **8** without customer delivery date.
- The missing timestamps are preserved as NULL and flagged in Silver.
 
---
 
## 7. Chronological Consistency
 
| Check | Orders |
|---|---:|
| Approval before purchase | 0 |
| Customer delivery before purchase | 0 |
| Estimated delivery before purchase | 0 |
| Carrier before purchase | **166** |
| Carrier before approval | **1,359** |
| Customer delivery before carrier | **23** |
 
### Breakdown by status
 
| Anomaly | delivered | shipped | Total |
|---|---:|---:|---:|
| Carrier before approval | 1,350 | 9 | 1,359 |
| Carrier before purchase | 165 | 1 | 166 |
| Customer delivery before carrier | 23 | 0 | 23 |
 
### Reconciliation and overlap
- Carrier before approval: 1,359 anomalies and 1,359 distinct orders, so each affected order is counted once.
- Only one multi-flag combination exists: **166 orders** have both *carrier before purchase* and *carrier before approval*. These 166 are included in the 1,359.
- The 23 *customer delivery before carrier* orders do not overlap with the other two.
- Distinct orders with at least one chronological anomaly: **1,382** (1,359 + 23). The counts must not be summed directly (1,548 would double count the 166).
 
### Size of the carrier-before-approval gaps
The 20 largest gaps were reviewed:
- One extreme case: order `7c48bb55...` (delivered), approval 2018-07-16, carrier 2018-01-26, a gap of **171 days**.
- The other 19 gaps range from about **6 to 9 days**.
- Twelve of the 20 share the same approval time window on 2017-09-13 (about 21:56 to 22:17), while their carrier dates fall between 2017-09-04 and 2017-09-06. Several others cluster on 2018-08-20 approvals.
 
**Observation:** the clustering of approval timestamps suggests that the approvals were recorded in bulk, after the goods had already been handed to the carrier.
 
**Hypothesis (not confirmed):** the approval timestamp was recorded late in the source system, or in a batch, so the sequence is wrong in the source rather than the delivery itself. The data cannot prove this.
 
**Decision:** keep all dates unchanged and flag the orders. The 171-day case is marked *review*.
 
---
 
## 8. Cross-Table Checks
 
| Check | Result |
|---|---|
| `customer_id` exists in `bronze.customers` | 0 unmatched rows |
| Orders with no rows in `bronze.order_items` | 775 |
 
| Status | Orders without items |
|---|---:|
| unavailable | 603 |
| canceled | 164 |
| created | 5 |
| invoiced | 2 |
| shipped | 1 |
| **Total** | **775** |
 
767 of the 775 are unavailable or canceled, which is expected because those orders normally never reach the items table. The remaining 8 (created, invoiced, shipped) are marked *review*. All 775 orders are kept in Silver. Together with the 98,666 orders that have items, they account for all 99,441 orders.
 
---
 
## 9. Key Findings
 
1. Identifiers are clean: no NULLs, spaces or duplicates, and every customer exists.
2. Status values are valid; 97.02% of orders are delivered.
3. All five timestamp columns are well formed and valid. NULLs exist only in the approval (160), carrier (1,783) and customer delivery (2,965) columns, mostly in statuses where they are expected.
4. Delivered orders with missing timestamps: 14 (approval), 2 (carrier), 8 (customer delivery).
5. 1,359 orders have a carrier date before approval, and 166 of them also have a carrier date before purchase. 23 orders have customer delivery before carrier. Distinct affected orders: 1,382.
6. The largest approval gap is 171 days; the rest of the top 20 are 6 to 9 days, with bulk-approval clustering.
7. 775 orders (0.78%) have no item rows, mostly unavailable or canceled.
 
---
 
## 10. Silver Layer Design
 
| Step | Rule |
|---|---|
| Text columns | trim |
| `order_status` | trim and lowercase |
| Timestamp columns | empty string to NULL, then cast to `TIMESTAMP` |
| Missing timestamps | preserve as NULL |
| Primary key | `order_id` |
| Load control | Bronze and Silver row counts must match |
 
### Data-quality flags
 
| Flag | Condition | Expected total |
|---|---|---:|
| `is_approval_missing_for_delivered` | delivered and approval is NULL | 14 |
| `is_carrier_date_missing` | delivered and carrier date is NULL | 2 |
| `is_customer_date_missing` | delivered and customer date is NULL | 8 |
| `is_carrier_before_purchase` | carrier date earlier than purchase | 166 |
| `is_carrier_before_approval` | carrier date earlier than approval | 1,359 |
| `is_delivered_before_carrier` | customer delivery earlier than carrier | 23 |
 
Flags are independent. One order can carry more than one.
 
### Procedures (`silver_orders_load_and_validate.sql`)
 
| Procedure | Purpose |
|---|---|
| `silver.load_orders()` | Full reload of `silver.silver_orders` with a row-count check |
| `silver.validate_orders()` | Compares the Silver table with the profiling results above (row count, unique `order_id`, status values, NULL counts and all six flag totals) and raises an exception on any mismatch |
 
```sql
CALL silver.load_orders();
CALL silver.validate_orders();
```
 
---
 
## 11. Conclusion
 
`bronze.orders` is complete, consistent in identifiers, statuses and timestamp formats, and contains chronological inconsistencies in a small share of orders (1,382 of 99,441, about 1.39%). All Bronze data is preserved unchanged; the Silver layer keeps every order and exposes the inconsistencies as independent flags.
 