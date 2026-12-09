-- BRONZE.ORDERS DATA PROFILING QUERIES
-- Formatting and section comments added for readability.
-- Query logic and conditions are preserved.

-- 1. INITIAL INSPECTION
SELECT *
FROM bronze.orders;


-- 2. ORDER_ID PROFILING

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

-- Check duplicates
SELECT order_id
FROM bronze.orders
GROUP BY order_id
HAVING COUNT(order_id) > 1;

/*
Observation:
No stray spaces were found, and no duplicate values were found
in this column.
*/


-- 3. CUSTOMER_ID PROFILING

-- Check leading/trailing spaces and NULL values
SELECT customer_id
FROM bronze.orders
WHERE customer_id LIKE ' %'
   OR customer_id LIKE '% '
   OR customer_id IS NULL
GROUP BY customer_id
HAVING COUNT(customer_id) >= 1;

-- Check duplicates
SELECT customer_id
FROM bronze.orders
GROUP BY customer_id
HAVING COUNT(customer_id) > 1;

-- Check empty strings
SELECT customer_id
FROM bronze.orders
WHERE customer_id = '';

/*
Observation:
No stray spaces were found, and no duplicate values were found
in this column.
*/


-- 4. ORDER_STATUS PROFILING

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
    'approved', 'created', 'processing', 'invoiced',
    'unavailable', 'canceled', 'shipped', 'delivered'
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

-- Result: all tests passed.


-- 5. ORDER_PURCHASE_TIMESTAMP PROFILING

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

-- Check expected timestamp pattern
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
    MIN(order_purchase_timestamp::timestamp) AS earlist_timestamp,
    MAX(order_purchase_timestamp::timestamp) AS latest_timestamp
FROM bronze.orders
WHERE pg_input_is_valid(
    TRIM(order_purchase_timestamp),
    'timestamp'
);


-- 6. ORDER_APPROVED_AT PROFILING

-- Count NULL values
SELECT COUNT(*)
FROM bronze.orders
WHERE TRIM(order_approved_at) IS NULL;
-- Total: 160 NULL rows.

-- Find earliest and latest valid timestamps
SELECT
    MIN(order_approved_at::timestamp) AS earlist_timestamp,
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
Findings:
160 NULL values:
- 141 in canceled orders
- 5 in created orders
- 14 in delivered orders

The 14 delivered orders indicate potential timestamp inconsistencies.
*/


-- 7. ORDER_DELIVERED_CARRIER_DATE PROFILING

-- Count NULL values
SELECT COUNT(*)
FROM bronze.orders
WHERE order_delivered_carrier_date IS NULL
GROUP BY order_delivered_carrier_date;
-- Total: 1,783 NULL values.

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
    MIN(order_delivered_carrier_date::timestamp) AS earlist_timestamp,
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
Findings:
1,783 NULL values:
- unavailable: 609
- canceled: 550
- invoiced: 314
- processing: 301
- Remaining 9 across created, approved, and delivered orders.
*/


-- 8. ORDER_DELIVERED_CUSTOMER_DATE PROFILING

-- Count NULL values
SELECT COUNT(*)
FROM bronze.orders
WHERE order_delivered_customer_date IS NULL;
-- Total: 2,965 NULL values.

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
            WHEN pg_input_is_valid(TRIM(order_delivered_customer_date), 'timestamp')
            THEN TRIM(order_delivered_customer_date)::timestamp
        END
    ) AS earliest_timestamp,
    MAX(
        CASE
            WHEN pg_input_is_valid(TRIM(order_delivered_customer_date), 'timestamp')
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

/*
Finding:
2,965 NULL values were identified. Missing values were analyzed
against order_status to distinguish expected missing timestamps in
undelivered or canceled orders from potential inconsistencies in
delivered orders.
*/


-- 9. ORDER_ESTIMATED_DELIVERY_DATE PROFILING

-- Check NULL values
SELECT COUNT(*)
FROM bronze.orders
WHERE order_estimated_delivery_date IS NULL;
-- No NULL values present.

-- Check missing estimated delivery dates by status
SELECT
    order_status,
    COUNT(*) AS total_orders
FROM bronze.orders
WHERE order_estimated_delivery_date IS NULL
GROUP BY order_status
ORDER BY total_orders DESC;


-- 10. DATE SEQUENCE / CHRONOLOGICAL CONSISTENCY CHECKS

-- Check customer delivery before purchase
SELECT *
FROM bronze.orders
WHERE
    order_purchase_timestamp IS NOT NULL
    AND order_delivered_customer_date IS NOT NULL
    AND pg_input_is_valid(TRIM(order_purchase_timestamp), 'timestamp')
    AND pg_input_is_valid(TRIM(order_delivered_customer_date), 'timestamp')
    AND TRIM(order_delivered_customer_date)::timestamp
        < TRIM(order_purchase_timestamp)::timestamp;
-- Result: 0 rows affected.

-- Check approval before purchase (approval timestamp earlier than purchase)
SELECT COUNT(*)
FROM bronze.orders
WHERE order_approved_at IS NOT NULL
  AND order_approved_at::timestamp < order_purchase_timestamp::timestamp;
-- Result: 0.

-- Check carrier date before approval
SELECT COUNT(*)
FROM bronze.orders
WHERE order_delivered_carrier_date IS NOT NULL
  AND order_approved_at IS NOT NULL
  AND order_delivered_carrier_date::timestamp < order_approved_at::timestamp;
-- Result: 1,356.

-- Check customer delivery before carrier pickup
SELECT COUNT(*)
FROM bronze.orders
WHERE order_delivered_customer_date IS NOT NULL
  AND order_delivered_carrier_date IS NOT NULL
  AND order_delivered_customer_date::timestamp < order_delivered_carrier_date::timestamp;
-- Result: 23.
