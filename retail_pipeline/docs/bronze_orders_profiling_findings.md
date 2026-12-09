# Bronze Orders – Data Profiling Findings

## 1. Purpose

This document records the findings from profiling `bronze.orders`. The executable SQL checks are kept separately in `bronze_orders_profiling.sql`.

## 2. Summary of Findings

| Column / check | Issue found | Silver-layer treatment |
|---|---:|---|
| `order_approved_at` | 160 NULLs; 14 in delivered orders | Keep NULL; flag delivered orders with missing approval timestamp |
| `order_delivered_carrier_date` | 1,783 NULLs; 2 in delivered orders | Keep NULL; flag delivered orders with missing carrier timestamp |
| `order_delivered_customer_date` | 2,965 NULLs; 8 in delivered orders | Keep NULL; flag delivered orders with missing customer-delivery timestamp |
| Carrier date earlier than approval | 1,356 records | Flag only; do not change dates |
| Customer delivery earlier than carrier date | 23 records | Flag only; do not change dates |

## 3. Identifier Findings

### `order_id`
- No leading or trailing spaces were found.
- No duplicate `order_id` values were found.
- NULL values were checked.

### `customer_id`
- Leading/trailing spaces and NULL values were checked.
- No duplicate `customer_id` values were found.
- Empty strings were checked.

## 4. Order Status Findings

The checks covered NULLs, empty strings, leading/trailing spaces, distinct status counts, unexpected status values, uppercase values, non-alphabetic characters, and status values with fewer than 10 records.

**Observation:** All order-status profiling tests passed.

**Silver treatment:** Trim the value and convert it to lowercase.

## 5. Timestamp Findings

### `order_purchase_timestamp`
The checks covered NULLs, empty strings, surrounding spaces, the expected timestamp pattern, timestamp validity, and earliest/latest valid timestamps. No issue count was recorded in the supplied findings for this column.

### `order_approved_at`
A total of **160 NULL values** were identified:

| Order status | NULL count |
|---|---:|
| canceled | 141 |
| created | 5 |
| delivered | 14 |
| **Total** | **160** |

The 14 delivered orders with missing approval timestamps are potential data-quality inconsistencies.

### `order_delivered_carrier_date`
A total of **1,783 NULL values** were identified:

| Order status | NULL count |
|---|---:|
| unavailable | 609 |
| canceled | 550 |
| invoiced | 314 |
| processing | 301 |
| created, approved, and delivered combined | 9 |
| **Total** | **1,783** |

The 2 delivered orders with missing carrier dates are potential data-quality inconsistencies.

### `order_delivered_customer_date`
A total of **2,965 NULL values** were identified. These were analyzed by order status to distinguish expected missing dates for orders not yet delivered from potential inconsistencies in delivered orders.

The profiling summary identifies **8 delivered orders** with missing customer-delivery timestamps.

### `order_estimated_delivery_date`
- No NULL values were found.

## 6. Chronological Consistency Findings

| Chronological check | Result |
|---|---:|
| Customer delivery before purchase | 0 |
| Approval timestamp earlier than purchase timestamp | 0 |
| Carrier timestamp earlier than approval timestamp | 1,356 |
| Customer-delivery timestamp earlier than carrier timestamp | 23 |

The 1,356 and 23 records were identified as date-sequence inconsistencies. These records should be flagged for investigation rather than silently corrected.

## 7. Silver-Layer Treatment

The profiling findings inform these transformations and quality checks:

1. Trim surrounding spaces from text fields.
2. Convert `order_status` to lowercase.
3. Convert empty timestamp strings to NULL before timestamp conversion.
4. Preserve missing timestamps as NULL; do not invent replacement dates.
5. Flag delivered orders missing approval, carrier, or customer-delivery timestamps.
6. Flag chronological inconsistencies.
7. Keep the Bronze source data unchanged.

## 8. Silver Data-Quality Flags

| Flag column | Condition |
|---|---|
| `is_approval_missing_for_delivered` | Status is `delivered` and `order_approved_at` is NULL |
| `is_carrier_date_missing` | Status is `delivered` and carrier date is NULL |
| `is_customer_date_missing` | Status is `delivered` and customer-delivery date is NULL |
| `is_carrier_before_approval` | Carrier date is earlier than approval date |
| `is_delivered_before_carrier` | Customer-delivery date is earlier than carrier date |

## 9. Conclusion

The Bronze orders table was profiled for identifier quality, order-status consistency, missing timestamps, timestamp validity, and chronological consistency.

Missing timestamps are retained as NULL because some are expected for orders that have not reached the relevant stage. Potential inconsistencies are carried into the Silver layer as data-quality flags. The profiling process does not modify the original Bronze records.
