SELECT * FROM bronze.order_payments

SELECT order_id FROM bronze.order_payments

SELECT
	  COUNT(*) FILTER (WHERE order_id IS NULL) AS null_rows,
	  COUNT(*) FILTER (WHERE order_id  ='') AS empty_rows,
	  COUNT(*) FILTER  (WHERE order_id  <> TRIM(order_id)) AS  spaces
FROM bronze.order_payments 
-- 0	0	0


--- orphan key

SELECT
	COUNT(*) AS orphan_key
FROM  bronze.order_payments AS op
LEFT JOIN bronze.orders AS o
ON op.order_id = o.order_id
WHERE o.order_id IS NULL
---0
---no null count



SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT order_id) AS distinct_orders,
    COUNT(*) - COUNT(DISTINCT order_id) AS additional_payment_rows
FROM bronze.order_payments;
--103886	99440	4446
SELECT COUNT(*) AS invalid_order_ids
FROM bronze.order_payments
WHERE order_id !~ '^[a-fA-F0-9]{32}$';

--Check orders without payments
SELECT COUNT(*) AS orders_without_payments
FROM bronze.orders AS o
LEFT JOIN bronze.order_payments AS op
    ON o.order_id = op.order_id
WHERE op.order_id IS NULL;
--1


SELECT
    MIN(LENGTH(order_id)) AS min_length,
    MAX(LENGTH(order_id)) AS max_length
FROM bronze.order_payments;

-- 32	32





SELECT DISTINCT(payment_sequential:: INTEGER)
FROM bronze.order_payments

SELECT
	COUNT(*) FILTER (WHERE payment_sequential IS NULL) AS null_rows,
	COUNT(*) FILTER (WHERE payment_sequential ='') AS empty_rows,
	COUNT(*) FILTER  (WHERE payment_sequential <> TRIM(payment_sequential))
FROM bronze.order_payments
0	0	0





SELECT 
	payment_sequential
FROM bronze.order_payments
WHERE payment_sequential !~ '^[0-9]+$'
--- no value returned

SELECT
    MIN(payment_sequential::INTEGER) AS min_sequence,
    MAX(payment_sequential::INTEGER) AS max_sequence
FROM bronze.order_payments;
-- 1	29


SELECT
    order_id,
    payment_sequential,
    COUNT(*) AS duplicate_count
FROM bronze.order_payments
GROUP BY order_id, payment_sequential
HAVING COUNT(*) > 1;
--- no value

SELECT
    order_id,
    MIN(payment_sequential::INTEGER) AS min_sequence,
    MAX(payment_sequential::INTEGER) AS max_sequence,
    COUNT(*) AS payment_count
FROM bronze.order_payments
GROUP BY order_id
HAVING MIN(payment_sequential::INTEGER) <> 1
    OR MAX(payment_sequential::INTEGER) <> COUNT(*);





SELECT
    o.order_id,
    o.order_status
FROM bronze.orders AS o
LEFT JOIN bronze.order_payments AS op
    ON o.order_id = op.order_id
WHERE op.order_id IS NULL;
---"bfbd0f9bdef84302105ad712db648a6c"	"delivered"



SELECT payment_type
FROM bronze.order_payments


SELECT 
	COUNT(*) FILTER (WHERE payment_type IS NUll) AS  null_rows,
	COUNT(*) FILTER (WHERE payment_type ='') AS  empty_rows,
	COUNT(*) FILTER (WHERE payment_type<> TRIM(payment_type)) as spaces
FROM bronze.order_payments

--0	0	0


SELECT 
 DISTINCT(payment_type) AS number_count
FROM bronze.order_payments



SELECT payment_type,
       COUNT(*) AS payments,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
FROM bronze.order_payments
GROUP BY payment_type
ORDER BY payments DESC;
/*
"credit_card"	76795
"boleto"	19784
"voucher"	5775
"debit_card"	1529

*/


SELECT COUNT(*) AS bad_format
FROM bronze.order_payments
WHERE payment_type !~ '^[a-z]+(_[a-z]+)*$';
--0

SELECT c.col,
    COUNT(*) FILTER (WHERE c.val IS NULL)                              AS null_rows,
    COUNT(*) FILTER (WHERE c.val = '')                                 AS empty_rows,
    COUNT(*) FILTER (WHERE c.val <> TRIM(c.val))                       AS padded_rows,
    COUNT(*) FILTER (WHERE c.val !~ '^[0-9]+(\.[0-9]+)?$')             AS not_a_number,
    COUNT(*) FILTER (WHERE c.val ~ '^[0-9]+(\.[0-9]{3,})$')            AS more_than_2_decimals,
    COUNT(*) FILTER (WHERE c.val ~ '^[0-9]+(\.[0-9]+)?$'
                       AND c.val::NUMERIC = 0)                         AS zero_rows,
    MIN(c.val::NUMERIC) FILTER (WHERE c.val ~ '^[0-9]+(\.[0-9]+)?$')   AS min_value,
    MAX(c.val::NUMERIC) FILTER (WHERE c.val ~ '^[0-9]+(\.[0-9]+)?$')   AS max_value
FROM bronze.order_payments p
CROSS JOIN LATERAL (VALUES
    ('payment_installments', p.payment_installments),
    ('payment_value',        p.payment_value)
) AS c(col, val)
GROUP BY c.col;

/*
"payment_installments"	0	0	0	0	0	2	0	24
"payment_value"	0	0	0	0	0	9	0.00	13664.08
*/


-- Installments and value by payment type
SELECT payment_type,
       COUNT(*) AS payments,
       MIN(payment_installments::INTEGER) AS min_inst,
       MAX(payment_installments::INTEGER) AS max_inst,
       COUNT(*) FILTER (WHERE payment_installments::INTEGER = 0) AS zero_installments,
       COUNT(*) FILTER (WHERE payment_value::NUMERIC = 0)        AS zero_value,
       ROUND(AVG(payment_value::NUMERIC), 2)                     AS avg_value,
       MAX(payment_value::NUMERIC)                               AS max_value
FROM bronze.order_payments
GROUP BY payment_type
ORDER BY payments DESC;
/*
"credit_card"	76795	0	24	2	0	163.32	13664.08
"boleto"	19784	1	1	0	0	145.03	7274.88
"voucher"	5775	1	1	0	6	65.70	3184.34
"debit_card"	1529	1	1	0	0	142.57	4445.50
"not_defined"	3	1	1	0	3	0.00	0.00

*/


-- Payments per order
SELECT payment_count, COUNT(*) AS orders
FROM (SELECT order_id, COUNT(*) AS payment_count
      FROM bronze.order_payments GROUP BY order_id) t
GROUP BY payment_count ORDER BY payment_count;
/*
1	96479
2	2382
3	301
4	108
5	52
6	36
7	28
8	11
9	9
10	5
11	8
12	8
13	3
14	2
15	2
19	2
21	1
22	1
26	1
29	1

*/
-- Sequence gaps (expected 0 rows)
SELECT order_id, MIN(payment_sequential::INTEGER) AS min_seq,
       MAX(payment_sequential::INTEGER) AS max_seq, COUNT(*) AS payments
FROM bronze.order_payments
GROUP BY order_id
HAVING MIN(payment_sequential::INTEGER) <> 1
    OR MAX(payment_sequential::INTEGER) <> COUNT(*);
--80 rows affected 
-- Total paid versus items total, per order (information; installment interest can explain gaps)
WITH pay AS (
    SELECT order_id, SUM(payment_value::NUMERIC) AS paid
    FROM bronze.order_payments GROUP BY order_id),
itm AS (
    SELECT order_id, SUM(price::NUMERIC + freight_value::NUMERIC) AS item_total
    FROM bronze.order_items GROUP BY order_id)
SELECT COUNT(*) AS orders_compared,
       COUNT(*) FILTER (WHERE ABS(p.paid - i.item_total) <= 0.01) AS matches_within_1_cent,
       COUNT(*) FILTER (WHERE p.paid > i.item_total + 0.01)       AS paid_more,
       COUNT(*) FILTER (WHERE p.paid < i.item_total - 0.01)       AS paid_less
FROM pay p JOIN itm i ON i.order_id = p.order_id;
--98665	98362	264	39
-- The one delivered order with no payment: what does it contain?
SELECT oi.order_id, COUNT(*) AS items,
       SUM(oi.price::NUMERIC + oi.freight_value::NUMERIC) AS item_total
FROM bronze.order_items oi
WHERE oi.order_id = 'bfbd0f9bdef84302105ad712db648a6c'
GROUP BY 1;
--"bfbd0f9bdef84302105ad712db648a6c"	3	143.46