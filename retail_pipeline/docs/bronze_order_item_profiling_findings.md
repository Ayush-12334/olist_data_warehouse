# Olist `bronze.order_items`: Data Profiling Report
 
| | |
|---|---|
| **Layer** | Bronze |
| **Table** | `bronze.order_items` |
| **Dataset** | Olist Brazilian E-Commerce |
| **Database** | PostgreSQL |
| **Status** | Profiling completed and signed off |
 
---
 
## 1. Objective
 
Understand the structure and quality of `bronze.order_items`, identify missing or invalid values, explain repeated `order_id` values, and define how the Silver layer should handle each column.
 
### Principles
 
- Bronze values are never deleted or corrected.
- Unusual values are classified as *review* or *error*. Only proven problems are errors.
- Causes are written as hypotheses unless the data proves them.
- Silver handles issues with casts and flags, not silent fixes.
 
---
 
## 2. Approach
 
All columns in Bronze are stored as TEXT, so the profiling relied on explicit casts and text-safe checks.
 
| Technique | Purpose |
|---|---|
| `IS NULL`, `TRIM(col) = ''`, `col <> TRIM(col)` | Missing values, empty strings, stray spaces |
| `pg_input_is_valid(TRIM(col), 'timestamp')` | Test timestamp validity before casting |
| `col::NUMERIC` | Numeric checks, ranges and sorting (text sorting is lexicographic) |
| `GROUP BY ... HAVING COUNT(*) > 1` | Duplicate keys |
| `PERCENTILE_CONT` | Median and 99th percentile |
| `LEFT JOIN ... WHERE parent IS NULL` | Referential integrity (orphan rows) |
| `COUNT(*) FILTER (WHERE ...)` | Conditional counts in a single pass |
 
---
 
## 3. Table Overview
 
| Metric | Result |
|---|---:|
| Total records | 112,650 |
| Distinct orders | 98,666 |
| Distinct products | 32,951 |
| Maximum `order_item_id` | 21 |
 
---
 
## 4. Column Results
 
| Column | Result | Silver action |
|---|---|---|
| `order_id` | Clean; repeats expected | trim |
| `order_item_id` | Clean; continuous 1..n per order | cast to INT |
| `product_id` | Clean | trim |
| `seller_id` | Clean | trim |
| `shipping_limit_date` | Valid; 4 rows with 2020 deadlines | cast to TIMESTAMP, add suspicious-date flag |
| `price` | Clean; high-value tier reviewed | cast to NUMERIC(10,2) |
| `freight_value` | Clean; 383 zero-freight rows explained | cast to NUMERIC(10,2), optional free-shipping flag |
 
---
 
## 5. Column Profiling
 
### 5.1 `order_id`
 
**Checks:** NULL values, leading/trailing spaces, repeated values.
 
**Findings**
- No NULLs and no leading or trailing spaces.
- Repeated `order_id` values exist.
 
**Observation:** repetition is expected because one order can contain several items, so `order_id` alone is not unique in this table.
 
### 5.2 `order_item_id`
 
**Checks:** NULL values, distinct values, maximum, distribution, single vs multiple-item orders, duplicate `(order_id, order_item_id)` pairs, sequence continuity.
 
**Findings**
- No NULLs. 21 distinct values. Maximum is 21.
- No duplicate `(order_id, order_item_id)` combinations, so this pair uniquely identifies an item row.
- The continuity query returned zero rows: item sequences start at 1 and have no gaps within an order.
 
**Observation:** `order_item_id` is the item's position within an order and restarts at 1 for each order.
 
| `order_item_id` | Rows | | `order_item_id` | Rows |
|---:|---:|---|---:|---:|
| 1 | 98,666 | | 12 | 13 |
| 2 | 9,803 | | 13 | 8 |
| 3 | 2,287 | | 14 | 7 |
| 4 | 965 | | 15 | 5 |
| 5 | 460 | | 16 | 3 |
| 6 | 256 | | 17 | 3 |
| 7 | 58 | | 18 | 3 |
| 8 | 36 | | 19 | 3 |
| 9 | 28 | | 20 | 3 |
| 10 | 25 | | 21 | 1 |
| 11 | 17 | | | |
 
The counts sum to 112,650.
 
| Order category | Orders | % |
|---|---:|---:|
| Single-item | 88,863 | 90.06% |
| Multiple-item | 9,803 | 9.94% |
| Total | 98,666 | 100% |
 
Several item rows in one order do not have to be different products; the same product can appear more than once.
 
```sql
-- Continuity check (returned zero rows)
SELECT order_id
FROM bronze.order_items
GROUP BY order_id
HAVING MAX(order_item_id::INT) <> COUNT(*)
    OR MIN(order_item_id::INT) <> 1;
```
 
### 5.3 `product_id`
 
**Checks:** NULL values, leading/trailing spaces, repeated product IDs.
 
**Findings**
- No NULLs and no leading or trailing spaces.
- 32,951 distinct products across 112,650 rows. Repeats are expected because the same product is sold in many orders.
 
### 5.4 `seller_id`
 
**Checks:** NULL values and basic profiling.
 
**Findings**
- No NULLs found.
- Seller IDs were used in the freight investigation (section 5.7).
 
### 5.5 `shipping_limit_date`
 
**Data type:** TEXT, in `YYYY-MM-DD HH:MM:SS` format.
 
**Checks:** minimum and maximum dates, comparison with purchase, approval, carrier and delivery timestamps, deadlines before purchase, gap between purchase and deadline, timestamp validity, NULL count, repeated-order item check.
 
**Findings**
- Range: 2016-09-19 to 2020-04-09.
- 0 invalid timestamps and 0 NULLs.
- No deadline occurs before its purchase date.
- No deadline exactly matches the checked order timestamps.
- **4 rows (3 distinct orders, one order appears twice) have deadlines in 2020**, about 1,052 to 1,056 days after purchase. Other order activity is from 2016 to 2018.
- Clear break in the gap distribution: the next largest gaps are 148, 97, 93 and 92 days, and nothing lies between 148 and 1,052.
- Gaps of about 90 to 150 days are unusual but plausible. Treated as *review*, not *error*.
- The repeated order `c2bb89b5c1dd978d507284be78a04cb2` has two rows with `order_item_id` 1 and 2, the same product and seller. They are separate item rows, not duplicates.
 
**Hypothesis:** source data entry or system error. Cannot be confirmed from the data alone.
 
**Decision:** keep raw values in Bronze. In Silver, cast to `TIMESTAMP` and add `is_shipping_date_suspicious = TRUE` where the gap between purchase and deadline exceeds 365 days.
 
### 5.6 `price`
 
**Data type:** TEXT.
 
**Checks:** NULLs, spaces, empty strings, numeric convertibility, negative values, zero values, more than two decimals, minimum, maximum, average, median, 99th percentile, top prices.
 
**Findings**
- No NULLs, spaces, empty strings or invalid numeric values.
- No negative or zero prices and no values with more than two decimal places.
 
| Metric | Value |
|---|---:|
| Minimum | 0.85 |
| Median | 74.99 |
| Average | 120.65 |
| 99th percentile | 890.00 |
| Maximum | 6,735.00 |
 
**Outlier review**
- The maximum is about 7.6 times the 99th percentile, so the top prices were reviewed.
- The highest prices step down gradually: 6,735.00, 6,729.00, 6,499.00, 4,799.00, 4,690.00, 4,590.00, 4,399.87, 4,099.99 and 4,059.00. There is no isolated spike.
- Seller `59417c56...` accounts for two of the top five rows.
- Conclusion: a plausible high-value tier, marked *review*, not *error*.
 
**Decision:** keep raw. Cast to `NUMERIC(10,2)` in Silver.
 
### 5.7 `freight_value`
 
**Data type:** TEXT.
 
**Checks:** NULLs, spaces, empty strings, numeric convertibility, negative values, more than two decimals, minimum, maximum, average, zero-freight rows by order status, seller and product, positive-price check, seller-filtered monthly reconciliation.
 
**Findings**
- No NULLs, spaces, empty strings, invalid numbers, negative values, or values with more than two decimals.
 
| Metric | Value |
|---|---:|
| Minimum | 0.00 |
| Average | 19.99 |
| Maximum | 409.68 |
 
- **383 rows have `freight_value = 0.00`** (about 0.34% of 112,650 rows).
 
| Order status | Zero-freight rows | % |
|---|---:|---:|
| Delivered | 381 | 99.48% |
| Shipped | 2 | 0.52% |
| Total | 383 | 100% |
 
- All 383 rows have a positive product price. These are priced items with no freight charge, not empty records.
- The rows come from only **9 sellers**. The top 4 account for 369 rows (about 96%).
 
| Seller | Total rows | Zero-freight rows | % zero |
|---|---:|---:|---:|
| `7d13fca1...` | 578 | 158 | 27.3% |
| `955fee92...` | 1,499 | 99 | 6.6% |
| `4869f7a5...` | 1,156 | 56 | 4.8% |
| `1f50f920...` | 1,931 | 56 | 2.9% |
 
- Zero freight is not a blanket policy for any seller.
- For seller `7d13fca1...`, all 158 zero-freight rows belong to one product (`53b36df6...`), which has 214 rows for that seller.
 
**Monthly analysis for that seller and product**
```sql
SELECT
    DATE_TRUNC('month', shipping_limit_date::TIMESTAMP) AS month,
    COUNT(*) AS rows_total,
    COUNT(*) FILTER (WHERE freight_value::NUMERIC = 0) AS zero_freight_rows
FROM bronze.order_items
WHERE product_id = '53b36df67ebb7c41585e8d54d6772e08'
  AND seller_id  = '7d13fca15225358621be4086e1eb0964'
GROUP BY 1
ORDER BY 1;
```
 
| Month | Rows | Zero-freight rows |
|---|---:|---:|
| 2018-02 | 1 | 0 |
| 2018-03 | 20 | 0 |
| 2018-04 | 29 | 13 |
| 2018-05 | 146 | 145 |
| 2018-06 | 3 | 0 |
| 2018-07 | 13 | 0 |
| 2018-08 | 2 | 0 |
| **Total** | **214** | **158** |
 
The totals reconcile with the seller-level figures. Zero freight appears only in April and May 2018, in 145 of 146 rows in May. Months are based on `shipping_limit_date`, which approximates the order month.
 
**Hypothesis:** a time-limited, product-level free-shipping campaign. Cannot be confirmed from the data alone, and the pattern does not look like a data error.
 
**Decision:** keep raw values. Cast to `NUMERIC(10,2)` in Silver and optionally add `is_free_shipping` where `freight_value = 0`.
 
---
 
## 6. Table-Level Checks
 
| Check | Result |
|---|---|
| Duplicate `(order_id, order_item_id)` | No duplicates |
| Item sequence continuity | Zero rows returned |
| `order_id` exists in `bronze.orders` | 0 unmatched rows |
| `product_id` exists in `bronze.products` | 0 unmatched rows |
| `seller_id` exists in `bronze.sellers` | 0 unmatched rows |
 
Every item row has a valid parent order, product and seller, so there are no orphan records.
 
```sql
SELECT COUNT(*) FROM bronze.order_items oi
LEFT JOIN bronze.orders o ON o.order_id = oi.order_id
WHERE o.order_id IS NULL;
 
SELECT COUNT(*) FROM bronze.order_items oi
LEFT JOIN bronze.products p ON p.product_id = oi.product_id
WHERE p.product_id IS NULL;
 
SELECT COUNT(*) FROM bronze.order_items oi
LEFT JOIN bronze.sellers s ON s.seller_id = oi.seller_id
WHERE s.seller_id IS NULL;
```
 
---
 
## 7. Key Findings
 
1. No NULLs in `order_id`, `order_item_id`, `product_id`, `seller_id` or `shipping_limit_date`.
2. Repeated `order_id` values are expected: 90.06% of orders have one item and 9.94% have several.
3. `(order_id, order_item_id)` is unique and item sequences are continuous.
4. Every row has a valid parent order, product and seller.
5. `price` has no format problems. Median 74.99, average 120.65, P99 890.00, maximum 6,735.00. The highest prices form a gradual tier.
6. 383 zero-freight rows (about 0.34%) come from 9 sellers. For the largest seller, all zero freight belongs to one product and falls in April and May 2018, which fits a promotion (hypothesis).
7. 4 rows (3 orders) have `shipping_limit_date` in 2020, about 1,052 to 1,056 days after purchase. They are flagged for Silver, not corrected.
8. All `shipping_limit_date` values are valid timestamps.
 
---
 
## 8. Silver Layer Design
 
| Column | Bronze | Silver | Rule |
|---|---|---|---|
| `order_id` | TEXT | TEXT | trim |
| `order_item_id` | TEXT | INT | cast |
| `product_id` | TEXT | TEXT | trim |
| `seller_id` | TEXT | TEXT | trim |
| `shipping_limit_date` | TEXT | TIMESTAMP | cast; add `is_shipping_date_suspicious` (gap over 365 days) |
| `price` | TEXT | NUMERIC(10,2) | cast |
| `freight_value` | TEXT | NUMERIC(10,2) | cast; optional `is_free_shipping` (value = 0) |
 
Bronze data remains unchanged throughout.
 