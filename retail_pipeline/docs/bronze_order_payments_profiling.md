# Olist `bronze.order_payments`: Data Profiling Report
 
| | |
|---|---|
| **Table** | `bronze.order_payments` (PostgreSQL, all columns stored as TEXT) |
| **Rows** | 103,886 (one row per payment) |
| **Key** | (`order_id`, `payment_sequential`) |
| **Status** | Profiling completed |
 
## 1. Summary
 
This table records how each order was paid. One order can have several payments.
The data is complete and well formed. A few records need a second look. They are flagged in Silver, not changed or deleted.
 
## 2. Column checks
 
| Column | Result |
|---|---|
| `order_id` | 0 NULL / empty / padded, 32 characters, 0 format violations, 0 orphans, 99,440 distinct |
| `payment_sequential` | 0 NULL / empty / padded / non-integer, range 1 to 29 |
| `payment_type` | 0 NULL / empty / padded / bad format, 5 values |
| `payment_installments` | 0 NULL / empty / padded / non-numeric, range 0 to 24 |
| `payment_value` | 0 NULL / empty / padded / non-numeric, 0 with over 2 decimals, range 0.00 to 13,664.08 |
 
No (`order_id`, `payment_sequential`) pair repeats.
 
| Payment type | Payments | Share | Average value |
|---|---:|---:|---:|
| credit_card | 76,795 | 73.92% | 163.32 |
| boleto | 19,784 | 19.04% | 145.03 |
| voucher | 5,775 | 5.56% | 65.70 |
| debit_card | 1,529 | 1.47% | 142.57 |
| not_defined | 3 | under 0.01% | 0.00 |
 
96,479 orders have one payment and 2,961 have more than one.
 
## 3. Findings to review
 
| # | Finding | Count |
|---|---|---|
| 1 | Payment type `not_defined`, all with value 0.00 | 3 rows |
| 2 | Payment value 0.00 (6 voucher, 3 not_defined) | 9 rows |
| 3 | Credit card payments with 0 installments (58.69 and 129.94) | 2 rows |
| 4 | Payment sequence starts at 2, so payment 1 is missing | 80 orders |
| 5 | Total paid differs from items plus freight by more than 0.01 | 303 orders |
| 6 | Delivered order `bfbd0f9bdef84302105ad712db648a6c` has no payment (3 items, 143.46) | 1 order |
 
### Amount differences (finding 5)
 
98,665 orders have both payments and items. 98,362 match.
 
| Size of difference | Paid more | Paid less |
|---|---:|---:|
| Up to 1 | 32 | 22 |
| Over 1, up to 10 | 141 | 10 |
| Over 10 | 91 | 7 |
| **Total** | **264** | **39** |
 
**Hypothesis:** some overpayments may be installment interest. This was not tested. The data does not explain the underpayments.
 
## 4. Silver rules
 
- Trim text, lowercase `payment_type`, convert numbers to INTEGER and NUMERIC(10,2).
- Keep every row and every original value.
 
| Flag | Meaning | Expected |
|---|---|---|
| `is_payment_type_undefined` | Type is `not_defined` | 3 rows |
| `is_zero_value` | Value is 0 | 9 rows |
| `is_zero_installments` | Installments is 0 | 2 rows |
| `is_sequence_gap` | Order's payment numbers are not 1, 2, 3… | 80 orders |
| `is_amount_mismatch` | Order's total paid differs from its item total | 303 orders |
 
The last two flags are set on every payment row of an affected order, so count distinct orders, not rows.
Orders with payments but no items are not compared, so their mismatch flag is 0.
 
## 5. Run order
 
```sql
CALL silver.load_orders();
CALL silver.load_order_items();
CALL silver.load_order_payments();
CALL silver.validate_order_payments();
```
 