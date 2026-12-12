# BRONZE.ORDERS — DATA PROFILING QUERIES

-- ============================================================
-- 1. INITIAL INSPECTION
-- ============================================================

SELECT *
FROM bronze.orders;


-- ============================================================
-- 2. ORDER_ID PROFILING
-- ============================================================

-- Check leading/trailing spaces and NULL values
SELECT order_id
FROM bronze.orders
WHERE order_id LIKE ' %'
   OR order_id LIKE '% '
   OR order_id IS NULL;

-- Check NULL values
SELECT order_id
FROM bronze.orders
WHERE order_id IS NULL;

-- Check duplicate values
SELECT order_id
FROM bronze.orders
GROUP BY order_id
HAVING COUNT(order_id) > 1;

/*
OBSERVATION:
- No leading/trailing spaces found.
- No NULL values found.
- No duplicate values found.
*/


-- ============================================================
-- 3. CUSTOMER_ID PROFILING
-- ============================================================

-- Check leading/trailing spaces and NULL values
SELECT customer_id
FROM bronze.orders
WHERE customer_id LIKE ' %'
   OR customer_id LIKE '% '
   OR customer_id IS NULL
GROUP BY customer_id
HAVING COUNT(customer_id) >= 1;

-- Check duplicate values
SELECT customer_id
FROM bronze.orders
GROUP BY customer_id
HAVING COUNT(customer_id) > 1;

-- Check empty strings
SELECT customer_id
FROM bronze.orders
WHERE customer_id = '';

/*
OBSERVATION:
- No leading/trailing spaces found.
- No duplicate values found.
- No empty strings found.
*/


-- ============================================================
-- 4. ORDER_STATUS PROFILING
-- ============================================================

-- Check NULL values and leading/trailing spaces
SELECT order_status
FROM bronze.orders
WHERE order_status IS NULL
   OR order_status LIKE ' %'
   OR order_status LIKE '% ';

-- Check empty strings
SELECT order_status
FROM bronze.orders
WHERE order_status = '';

-- Count each distinct status
SELECT
    DISTINCT(order_status),
    COUNT(order_status) AS order_count
FROM bronze.orders
GROUP BY order_status
ORDER BY COUNT(order_status) ASC;

-- Sum status counts
SELECT SUM(order_count)
FROM (
    SELECT
        DISTINCT(order_status),
        COUNT(order_status) AS order_count
    FROM bronze.orders
    GROUP BY order_status
) AS status_count;

-- Check unexpected status values
SELECT order_status
FROM bronze.orders
WHERE order_status NOT IN (
    'approved',
    'created',
    'processing',
    'invoiced',
    'unavailable',
    'canceled',
    'shipped',
    'delivered'
)
AND order_status IS NOT NULL;

-- Check uppercase values
SELECT order_status
FROM bronze.orders
WHERE LOWER(order_status) <> order_status;

-- Check non-alphabetic characters
SELECT order_status
FROM bronze.orders
WHERE order_status ~ '[^a-zA-Z]';

-- Find statuses with fewer than 10 records
SELECT
    order_status,
    COUNT(*) AS frequency
FROM bronze.orders
GROUP BY order_status
HAVING COUNT(*) < 10
ORDER BY frequency;

/*
OBSERVATION:
- All tests passed.
- No unexpected status values were identified.
*/


-- ============================================================
-- 5. ORDER_PURCHASE_TIMESTAMP PROFILING
-- ============================================================

-- Check NULL values
SELECT order_purchase_timestamp
FROM bronze.orders
WHERE order_purchase_timestamp IS NULL;

-- Check empty strings
SELECT *
FROM bronze.orders
WHERE TRIM(order_purchase_timestamp) = '';

-- Check leading/trailing spaces
SELECT order_purchase_timestamp
FROM bronze.orders
WHERE order_purchase_timestamp <> TRIM(order_purchase_timestamp);

-- Check expected timestamp pattern: YYYY-MM-DD HH:MM:SS
SELECT order_purchase_timestamp
FROM bronze.orders
WHERE order_purchase_timestamp !~
'^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$';

-- Check invalid timestamp values
SELECT order_purchase_timestamp
FROM bronze.orders
WHERE order_purchase_timestamp IS NOT NULL
  AND TRIM(order_purchase_timestamp) <> ''
  AND NOT pg_input_is_valid(
      TRIM(order_purchase_timestamp),
      'timestamp'
  );

-- Find earliest and latest valid timestamps
SELECT
    MIN(order_purchase_timestamp::timestamp) AS earliest_timestamp,
    MAX(order_purchase_timestamp::timestamp) AS latest_timestamp
FROM bronze.orders
WHERE pg_input_is_valid(
    TRIM(order_purchase_timestamp),
    'timestamp'
);

/*
OBSERVATION:
- Record the results of the above checks after execution.
*/


-- ============================================================
-- 6. ORDER_APPROVED_AT PROFILING
-- ============================================================

-- Count NULL values
SELECT COUNT(*)
FROM bronze.orders
WHERE TRIM(order_approved_at) IS NULL;

-- RESULT: 160 NULL values.

-- Check empty strings
SELECT *
FROM bronze.orders
WHERE TRIM(order_approved_at) = '';

-- RESULT: No empty approval timestamps.

-- Check leading/trailing spaces
SELECT order_approved_at
FROM bronze.orders
WHERE order_approved_at <> TRIM(order_approved_at);

-- RESULT: No leading/trailing spaces found.

-- Find earliest and latest valid timestamps
SELECT
    MIN(order_approved_at::timestamp) AS earliest_timestamp,
    MAX(order_approved_at::timestamp) AS latest_timestamp
FROM bronze.orders
WHERE pg_input_is_valid(
    TRIM(order_approved_at),
    'timestamp'
);

-- Check invalid timestamp values
SELECT order_approved_at
FROM bronze.orders
WHERE order_approved_at IS NOT NULL
  AND TRIM(order_approved_at) <> ''
  AND NOT pg_input_is_valid(
      TRIM(order_approved_at),
      'timestamp'
  );

-- Check expected timestamp pattern
SELECT order_approved_at
FROM bronze.orders
WHERE order_approved_at !~
'^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$';

-- Count NULL approval timestamps by status
SELECT
    order_status,
    COUNT(*) AS count_of_each_order_status
FROM (
    SELECT
        order_status,
        order_purchase_timestamp,
        order_approved_at
    FROM bronze.orders
    WHERE order_approved_at IS NULL
) AS status_count
GROUP BY order_status;

-- Inspect delivered orders with missing approval timestamps
SELECT
    order_id,
    order_status,
    order_purchase_timestamp,
    order_approved_at,
    order_delivered_carrier_date,
    order_delivered_customer_date
FROM bronze.orders
WHERE order_approved_at IS NULL
  AND order_status = 'delivered';

/*
FINDINGS:
- 160 NULL values.
- 141 in canceled orders.
- 5 in created orders.
- 14 in delivered orders.

The 14 delivered orders indicate potential timestamp inconsistencies.
*/


-- ============================================================
-- 7. ORDER_DELIVERED_CARRIER_DATE PROFILING
-- ============================================================

-- Count NULL values
SELECT COUNT(*)
FROM bronze.orders
WHERE order_delivered_carrier_date IS NULL
GROUP BY order_delivered_carrier_date;

-- RESULT: 1,783 NULL values.

-- Check invalid timestamp values
SELECT order_delivered_carrier_date
FROM bronze.orders
WHERE order_delivered_carrier_date IS NOT NULL
  AND TRIM(order_delivered_carrier_date) <> ''
  AND NOT pg_input_is_valid(
      TRIM(order_delivered_carrier_date),
      'timestamp'
  );

-- Check expected timestamp pattern
SELECT order_delivered_carrier_date
FROM bronze.orders
WHERE order_delivered_carrier_date !~
'^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$';

-- Find earliest and latest valid timestamps
SELECT
    MIN(order_delivered_carrier_date::timestamp) AS earliest_timestamp,
    MAX(order_delivered_carrier_date::timestamp) AS latest_timestamp
FROM bronze.orders
WHERE pg_input_is_valid(
    TRIM(order_delivered_carrier_date),
    'timestamp'
);

-- Inspect rows with missing carrier dates
SELECT
    order_id,
    order_status,
    order_purchase_timestamp,
    order_approved_at,
    order_delivered_carrier_date,
    order_delivered_customer_date,
    order_estimated_delivery_date
FROM bronze.orders
WHERE order_delivered_carrier_date IS NULL;

-- Count missing carrier dates by status
SELECT
    order_status,
    COUNT(*)
FROM bronze.orders
WHERE order_delivered_carrier_date IS NULL
GROUP BY order_status
ORDER BY COUNT(*) DESC;

/*
FINDINGS:
- 1,783 NULL values.
- 609 unavailable.
- 550 canceled.
- 314 invoiced.
- 301 processing.
- Remaining 9 across created, approved, and delivered orders.
*/


-- ============================================================
-- 8. ORDER_DELIVERED_CUSTOMER_DATE PROFILING
-- ============================================================

-- Count NULL values
SELECT COUNT(*)
FROM bronze.orders
WHERE order_delivered_customer_date IS NULL;

-- RESULT: 2,965 NULL values.

-- Check empty strings
SELECT *
FROM bronze.orders
WHERE TRIM(order_delivered_customer_date) = '';

-- Check leading/trailing spaces
SELECT order_delivered_customer_date
FROM bronze.orders
WHERE order_delivered_customer_date <> TRIM(order_delivered_customer_date);

-- Check expected timestamp pattern
SELECT order_delivered_customer_date
FROM bronze.orders
WHERE order_delivered_customer_date !~
'^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$';

-- Check invalid timestamp values
SELECT order_delivered_customer_date
FROM bronze.orders
WHERE order_delivered_customer_date IS NOT NULL
  AND TRIM(order_delivered_customer_date) <> ''
  AND NOT pg_input_is_valid(
      TRIM(order_delivered_customer_date),
      'timestamp'
  );

-- Find earliest and latest valid timestamps
SELECT
    MIN(
        CASE
            WHEN pg_input_is_valid(
                TRIM(order_delivered_customer_date),
                'timestamp'
            )
            THEN TRIM(order_delivered_customer_date)::timestamp
        END
    ) AS earliest_timestamp,
    MAX(
        CASE
            WHEN pg_input_is_valid(
                TRIM(order_delivered_customer_date),
                'timestamp'
            )
            THEN TRIM(order_delivered_customer_date)::timestamp
        END
    ) AS latest_timestamp
FROM bronze.orders;

-- Count missing customer delivery dates by status
SELECT
    order_status,
    COUNT(*) AS total_orders
FROM bronze.orders
WHERE order_delivered_customer_date IS NULL
GROUP BY order_status
ORDER BY total_orders DESC;

-- Include both NULL and empty-string values in the status breakdown
SELECT
    order_status,
    COUNT(*) AS missing_customer_dates
FROM bronze.orders
WHERE order_delivered_customer_date IS NULL
   OR TRIM(order_delivered_customer_date) = ''
GROUP BY order_status
ORDER BY missing_customer_dates DESC;

/*
FINDINGS:
- 2,965 missing values were identified.
- shipped: 1,107
- canceled: 619
- unavailable: 609
- invoiced: 314
- processing: 301
- delivered: 8
- created: 5
- approved: 2

The 8 delivered orders indicate potential timestamp inconsistencies.
*/


-- ============================================================
-- 9. ORDER_ESTIMATED_DELIVERY_DATE PROFILING
-- ============================================================

-- Check NULL values
SELECT COUNT(*)
FROM bronze.orders
WHERE order_estimated_delivery_date IS NULL;

-- RESULT: No NULL values present.

-- Check missing estimated delivery dates by status
SELECT
    order_status,
    COUNT(*) AS total_orders
FROM bronze.orders
WHERE order_estimated_delivery_date IS NULL
GROUP BY order_status
ORDER BY total_orders DESC;

/*
OBSERVATION:
- No NULL values found.
*/


-- ============================================================
-- 10. DATE SEQUENCE / CHRONOLOGICAL CONSISTENCY CHECKS
-- ============================================================

-- Check customer delivery before purchase
SELECT *
FROM bronze.orders
WHERE order_purchase_timestamp IS NOT NULL
  AND order_delivered_customer_date IS NOT NULL
  AND pg_input_is_valid(
      TRIM(order_purchase_timestamp),
      'timestamp'
  )
  AND pg_input_is_valid(
      TRIM(order_delivered_customer_date),
      'timestamp'
  )
  AND TRIM(order_delivered_customer_date)::timestamp
      < TRIM(order_purchase_timestamp)::timestamp;

-- RESULT: 0 rows.

-- Check approval before purchase
SELECT COUNT(*)
FROM bronze.orders
WHERE order_approved_at IS NOT NULL
  AND order_approved_at::timestamp
      < order_purchase_timestamp::timestamp;

-- RESULT: 0.

-- Check carrier date before approval
SELECT COUNT(*)
FROM bronze.orders
WHERE order_delivered_carrier_date IS NOT NULL
  AND order_approved_at IS NOT NULL
  AND order_delivered_carrier_date::timestamp
      < order_approved_at::timestamp;

-- RESULT: 1,359.

-- Check customer delivery before carrier pickup
SELECT COUNT(*)
FROM bronze.orders
WHERE order_delivered_customer_date IS NOT NULL
  AND order_delivered_carrier_date IS NOT NULL
  AND order_delivered_customer_date::timestamp
      < order_delivered_carrier_date::timestamp;

-- RESULT: 23.

-- Check carrier-before-approval anomalies by order status
SELECT
    order_status,
    COUNT(*) AS anomaly_count
FROM bronze.orders
WHERE order_delivered_carrier_date IS NOT NULL
  AND order_approved_at IS NOT NULL
  AND order_delivered_carrier_date::timestamp
      < order_approved_at::timestamp
GROUP BY order_status
ORDER BY anomaly_count DESC;

/*
RESULT:
- delivered: 1,350
- shipped: 9
- Total: 1,359.
*/

-- Inspect the 20 largest time differences
SELECT
    order_id,
    order_status,
    order_approved_at::timestamp AS approval_date,
    order_delivered_carrier_date::timestamp AS carrier_date,
    order_approved_at::timestamp
        - order_delivered_carrier_date::timestamp AS time_difference
FROM bronze.orders
WHERE order_delivered_carrier_date IS NOT NULL
  AND order_approved_at IS NOT NULL
  AND order_delivered_carrier_date::timestamp
      < order_approved_at::timestamp
ORDER BY time_difference DESC
LIMIT 20;

-- Check carrier date before purchase
SELECT COUNT(*) AS carrier_before_purchase
FROM bronze.orders
WHERE order_delivered_carrier_date IS NOT NULL
  AND order_purchase_timestamp IS NOT NULL
  AND order_delivered_carrier_date::timestamp
      < order_purchase_timestamp::timestamp;

-- RESULT: 166.

-- Check estimated delivery before purchase
SELECT COUNT(*) AS estimated_before_purchase
FROM bronze.orders
WHERE order_estimated_delivery_date IS NOT NULL
  AND order_purchase_timestamp IS NOT NULL
  AND order_estimated_delivery_date::timestamp
      < order_purchase_timestamp::timestamp;

-- RESULT: 0.


-- ============================================================
-- 11. CROSS-TABLE VALIDATION
-- ============================================================

-- Check orders with customer IDs that do not exist in customers
SELECT COUNT(*) AS unmatched_customers
FROM bronze.orders o
LEFT JOIN bronze.customers c
    ON o.customer_id = c.customer_id
WHERE c.customer_id IS NULL;

-- RESULT: 0 unmatched customers.

-- Find orders without matching order-item records
SELECT
    o.order_status,
    COUNT(*) AS orders_without_items
FROM bronze.orders o
LEFT JOIN bronze.order_items oi
    ON o.order_id = oi.order_id
WHERE oi.order_id IS NULL
GROUP BY o.order_status
ORDER BY orders_without_items DESC;

/*
RESULT:
- unavailable: 603
- canceled: 164
- created: 5
- invoiced: 2
- shipped: 1
- Total: 775 orders without matching item records.
*/


-- ============================================================
-- 12. ANOMALY RECONCILIATION
-- ============================================================

-- Verify total anomalies and distinct affected orders
SELECT
    COUNT(*) AS total_anomalies,
    COUNT(DISTINCT order_id) AS distinct_orders
FROM bronze.orders
WHERE order_delivered_carrier_date IS NOT NULL
  AND order_approved_at IS NOT NULL
  AND order_delivered_carrier_date::timestamp
      < order_approved_at::timestamp;

/*
RESULT:
- Total anomalies: 1,359.
- Distinct orders: 1,359.
*/


-- Count orders with two or more chronological anomalies
WITH anomaly_flags AS (
    SELECT
        order_id,

        CASE
            WHEN order_delivered_carrier_date IS NOT NULL
             AND order_purchase_timestamp IS NOT NULL
             AND order_delivered_carrier_date::timestamp
                 < order_purchase_timestamp::timestamp
            THEN 1 ELSE 0
        END AS carrier_before_purchase,

        CASE
            WHEN order_delivered_carrier_date IS NOT NULL
             AND order_approved_at IS NOT NULL
             AND order_delivered_carrier_date::timestamp
                 < order_approved_at::timestamp
            THEN 1 ELSE 0
        END AS carrier_before_approval,

        CASE
            WHEN order_delivered_customer_date IS NOT NULL
             AND order_delivered_carrier_date IS NOT NULL
             AND order_delivered_customer_date::timestamp
                 < order_delivered_carrier_date::timestamp
            THEN 1 ELSE 0
        END AS delivered_before_carrier

    FROM bronze.orders
)
SELECT
    COUNT(*) FILTER (
        WHERE carrier_before_purchase
            + carrier_before_approval
            + delivered_before_carrier >= 2
    ) AS orders_with_multiple_anomalies
FROM anomaly_flags;

-- RESULT: 166.


-- Identify the combinations of chronological anomalies
WITH anomaly_flags AS (
    SELECT
        order_id,

        CASE
            WHEN order_delivered_carrier_date IS NOT NULL
             AND order_purchase_timestamp IS NOT NULL
             AND order_delivered_carrier_date::timestamp
                 < order_purchase_timestamp::timestamp
            THEN 1 ELSE 0
        END AS carrier_before_purchase,

        CASE
            WHEN order_delivered_carrier_date IS NOT NULL
             AND order_approved_at IS NOT NULL
             AND order_delivered_carrier_date::timestamp
                 < order_approved_at::timestamp
            THEN 1 ELSE 0
        END AS carrier_before_approval,

        CASE
            WHEN order_delivered_customer_date IS NOT NULL
             AND order_delivered_carrier_date IS NOT NULL
             AND order_delivered_customer_date::timestamp
                 < order_delivered_carrier_date::timestamp
            THEN 1 ELSE 0
        END AS delivered_before_carrier

    FROM bronze.orders
)
SELECT
    carrier_before_purchase,
    carrier_before_approval,
    delivered_before_carrier,
    COUNT(*) AS order_count
FROM anomaly_flags
WHERE carrier_before_purchase
    + carrier_before_approval
    + delivered_before_carrier >= 2
GROUP BY
    carrier_before_purchase,
    carrier_before_approval,
    delivered_before_carrier
ORDER BY order_count DESC;

/*
RESULT:
carrier_before_purchase | carrier_before_approval | delivered_before_carrier | order_count
1                       | 1                       | 0                        | 166

INTERPRETATION:
All 166 orders with a carrier date before purchase also have a
carrier date before approval.

These 166 orders are included in the 1,359 carrier-before-approval
anomalies. Do not add the counts together.
*/







- BRONZE.ORDERS: REMAINING CHECKS
-- Run each block and paste the results back so the README can be completed.


-- 1. TOTAL ORDERS AND STATUS DISTRIBUTION
SELECT
    order_status,
    COUNT(*) AS orders,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
FROM bronze.orders
GROUP BY order_status
ORDER BY orders DESC;
/*
"delivered"	96478	97.02
"shipped"	1107	1.11
"canceled"	625	0.63
"unavailable"	609	0.61
"invoiced"	314	0.32
"processing"	301	0.30
"created"	5	0.01
"approved"	2	0.00
*/	



SELECT COUNT(*) AS total_orders FROM bronze.orders;


-- 2. FORMAT AND RANGE CHECKS FOR ALL FIVE TIMESTAMP COLUMNS (ONE RESULT SET)
-- Covers: NULLs, empty strings, padded values, wrong pattern,
-- invalid timestamps, earliest and latest valid values.
SELECT
    x.col,
    COUNT(*) FILTER (WHERE x.v IS NULL)                                   AS null_rows,
    COUNT(*) FILTER (WHERE TRIM(x.v) = '')                                AS empty_rows,
    COUNT(*) FILTER (WHERE x.v <> TRIM(x.v))                              AS padded_rows,
    COUNT(*) FILTER (WHERE x.v IS NOT NULL AND TRIM(x.v) <> ''
        AND x.v !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$') AS bad_pattern_rows,
    COUNT(*) FILTER (WHERE x.v IS NOT NULL AND TRIM(x.v) <> ''
        AND NOT pg_input_is_valid(TRIM(x.v), 'timestamp'))                AS invalid_rows,
    MIN(CASE WHEN pg_input_is_valid(TRIM(x.v), 'timestamp')
             THEN TRIM(x.v)::TIMESTAMP END)                               AS earliest,
    MAX(CASE WHEN pg_input_is_valid(TRIM(x.v), 'timestamp')
             THEN TRIM(x.v)::TIMESTAMP END)                               AS latest
FROM bronze.orders o
CROSS JOIN LATERAL (
    VALUES
        ('order_purchase_timestamp',      o.order_purchase_timestamp),
        ('order_approved_at',             o.order_approved_at),
        ('order_delivered_carrier_date',  o.order_delivered_carrier_date),
        ('order_delivered_customer_date', o.order_delivered_customer_date),
        ('order_estimated_delivery_date', o.order_estimated_delivery_date)
) AS x(col, v)
GROUP BY x.col
ORDER BY x.col;
/*"order_approved_at"	160	0	0	0	0	"2016-09-15 12:16:38"	"2018-09-03 17:40:06"
"order_delivered_carrier_date"	1783	0	0	0	0	"2016-10-08 10:34:01"	"2018-09-11 19:48:28"
"order_delivered_customer_date"	2965	0	0	0	0	"2016-10-11 13:46:32"	"2018-10-17 13:22:46"
"order_estimated_delivery_date"	0	0	0	0	0	"2016-09-30 00:00:00"	"2018-11-12 00:00:00"
"order_purchase_timestamp"	0	0	0	0	0	"2016-09-04 21:15:19"	"2018-10-17 17:30:18"
*/



-- 3. SIZE OF THE CARRIER-BEFORE-APPROVAL GAPS (1,359 ORDERS)
-- 3a. Gap distribution
SELECT
    CASE
        WHEN gap <= INTERVAL '1 hour'  THEN '1. up to 1 hour'
        WHEN gap <= INTERVAL '1 day'   THEN '2. 1 hour to 1 day'
        WHEN gap <= INTERVAL '7 days'  THEN '3. 1 to 7 days'
        ELSE                                '4. over 7 days'
    END AS gap_bucket,
    COUNT(*) AS orders
FROM (
    SELECT order_approved_at::TIMESTAMP - order_delivered_carrier_date::TIMESTAMP AS gap
    FROM bronze.orders
    WHERE order_delivered_carrier_date IS NOT NULL
      AND order_approved_at IS NOT NULL
      AND order_delivered_carrier_date::TIMESTAMP < order_approved_at::TIMESTAMP
) g
GROUP BY 1
ORDER BY 1;

-- 3b. The 20 largest gaps (output of the query already in the script)
SELECT
    order_id,
    order_status,
    order_approved_at::TIMESTAMP            AS approval_date,
    order_delivered_carrier_date::TIMESTAMP AS carrier_date,
    order_approved_at::TIMESTAMP - order_delivered_carrier_date::TIMESTAMP AS time_difference
FROM bronze.orders
WHERE order_delivered_carrier_date IS NOT NULL
  AND order_approved_at IS NOT NULL
  AND order_delivered_carrier_date::TIMESTAMP < order_approved_at::TIMESTAMP
ORDER BY time_difference DESC
LIMIT 20;
/*"7c48bb55e8e4f7e56d412e9653db37bc"	"delivered"	"2018-07-16 18:50:22"	"2018-01-26 13:35:00"	"171 days 05:15:22"
"1fab4ac9d85079b3da72a11475ae1685"	"delivered"	"2017-09-13 22:06:11"	"2017-09-04 13:10:23"	"9 days 08:55:48"
"0184d4ddb259e1a4cfc2871888cf97b8"	"delivered"	"2017-09-13 22:17:15"	"2017-09-04 14:05:50"	"9 days 08:11:25"
"1378f9601350615613cc8832d6789c5d"	"delivered"	"2017-09-13 22:03:51"	"2017-09-04 18:07:55"	"9 days 03:55:56"
"8554cb37f7158cb0b082a841d24a4589"	"delivered"	"2017-09-13 21:58:04"	"2017-09-04 19:12:19"	"9 days 02:45:45"
"cf72398d0690f841271b695bbfda82d2"	"delivered"	"2017-09-13 22:04:39"	"2017-09-04 20:12:41"	"9 days 01:51:58"
"40de47dfa620d667117e4a6067b6e1ec"	"delivered"	"2017-09-13 21:58:38"	"2017-09-04 20:36:58"	"9 days 01:21:40"
"bc4854efd86d9f42140c951c595d20c1"	"delivered"	"2017-09-13 22:00:51"	"2017-09-04 20:49:57"	"9 days 01:10:54"
"77ca435b03fbf991e5027e3776e37885"	"delivered"	"2017-09-13 21:56:08"	"2017-09-04 20:50:00"	"9 days 01:06:08"
"580f3268bc2075c5961b2d2929c7a35b"	"delivered"	"2017-09-13 22:03:42"	"2017-09-05 11:58:18"	"8 days 10:05:24"
"70f357cca87c1162357bf3c0a993cbe5"	"delivered"	"2017-09-13 22:04:49"	"2017-09-05 12:33:19"	"8 days 09:31:30"
"c3b8c17ee15e0e798c2e178b7d4c7f42"	"delivered"	"2017-09-13 22:08:55"	"2017-09-05 15:43:31"	"8 days 06:25:24"
"f6f0b2497c5a4ca89670186757ab2684"	"delivered"	"2017-07-05 17:09:11"	"2017-06-27 17:03:09"	"8 days 00:06:02"
"06eb87385425e5797a1a5c2cdb1b6559"	"delivered"	"2017-09-13 22:10:37"	"2017-09-06 21:10:11"	"7 days 01:00:26"
"6b80bb20190715d71c43efff617bd659"	"delivered"	"2017-03-01 10:51:46"	"2017-02-22 16:05:29"	"6 days 18:46:17"
"9d1780c1dba60f1e3fc99e1072979110"	"delivered"	"2018-03-26 09:10:13"	"2018-03-19 23:31:20"	"6 days 09:38:53"
"4387477eec4b3c89b39f3f454940d059"	"delivered"	"2018-08-20 15:56:29"	"2018-08-14 12:35:00"	"6 days 03:21:29"
"6dcf0aeb8b1eb4021c26e1d0e9394979"	"delivered"	"2018-08-20 15:59:18"	"2018-08-14 13:05:00"	"6 days 02:54:18"
"6e57e23ecac1ae881286657694444267"	"delivered"	"2018-08-20 15:55:42"	"2018-08-14 13:26:00"	"6 days 02:29:42"
"e73fe43cdcd166f7f0c6e3c2bf11a917"	"delivered"	"2018-08-20 15:57:28"	"2018-08-14 14:48:00"	"6 days 01:09:28"

*/

-- 4. STATUS BREAKDOWN FOR THE OTHER TWO ANOMALIES
SELECT order_status, COUNT(*) AS carrier_before_purchase
FROM bronze.orders
WHERE order_delivered_carrier_date IS NOT NULL
  AND order_purchase_timestamp IS NOT NULL
  AND order_delivered_carrier_date::TIMESTAMP < order_purchase_timestamp::TIMESTAMP
GROUP BY order_status
ORDER BY 2 DESC;
/*
"delivered"	165
"shipped"	1
*/

SELECT order_status, COUNT(*) AS delivered_before_carrier
FROM bronze.orders
WHERE order_delivered_customer_date IS NOT NULL
  AND order_delivered_carrier_date IS NOT NULL
  AND order_delivered_customer_date::TIMESTAMP < order_delivered_carrier_date::TIMESTAMP
GROUP BY order_status
ORDER BY 2 DESC;

/*
"delivered"	23
*/