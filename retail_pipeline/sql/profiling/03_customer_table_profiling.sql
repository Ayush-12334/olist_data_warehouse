SELECT * FROM bronze.customers

-- customer_id ---
SELECT customer_id FROM bronze.customers;

SELECT COUNT(*) FROM bronze.customers
WHERE customer_id = '';

SELECT COUNT(*) FROM bronze.customers
WHERE customer_id IS NULL;


SELECT COUNT(*) FROM bronze.customers
WHERE TRIM(customer_id) <> customer_id;


SELECT COUNT(*) FROM bronze.customers
GROUP BY customer_id
HAVING COUNT(customer_id) >1;

SELECT
    o.customer_id
FROM bronze.orders AS o
LEFT JOIN bronze.customers AS c
    ON o.customer_id = c.customer_id
WHERE c.customer_id IS NULL;

SELECT LENGTH(customer_id) AS len, COUNT(*) 
FROM bronze.customers GROUP BY LENGTH(customer_id);

SELECT COUNT(*)
FROM bronze.customers
WHERE customer_id !~ '^[a-z0-9]+$';

/* 
 REPORTS:
 1 :- There are 99441 rows in this table.
 2 :- No null value were found in this column
 3 :- There is no leading and trailing space in the column
 4 :- All the Customer_id is unique in this column
 5 :- There is No orphan key present in this column 
*/

SELECT customer_unique_id FROM bronze.customers;

SELECT customer_unique_id FROM bronze.customers
WHERE customer_unique_id='';

SELECT COUNT(*) FROM bronze.customers
WHERE customer_unique_id  IS NULL;


SELECT COUNT(*) FROM bronze.customers
WHERE TRIM(customer_unique_id) <> customer_unique_id;

SELECT COUNT(*) FROM bronze.customers
GROUP BY customer_unique_id
HAVING COUNT(customer_unique_id) >1;


SELECT
    COUNT(*)                              AS total_rows,
    COUNT(DISTINCT customer_unique_id)    AS distinct_people,
    COUNT(DISTINCT customer_id)           AS distinct_customer_ids
FROM bronze.customers;


SELECT
	order_per_person,
	COUNT(*) AS people	
FROM(
SELECT
	customer_unique_id,
	COUNT(*) AS order_per_person
FROM bronze.customers
GROUP BY customer_unique_id
) AS t 
GROUP BY order_per_person
ORDER BY order_per_person;	

SELECT 
	c.customer_unique_id, 
	COUNT(*) AS orders,
	MIN(o.order_purchase_timestamp) AS first_order, 
	MAX(o.order_purchase_timestamp) AS last_order
FROM bronze.customers c	
JOIN bronze.orders o ON o.customer_id = c.customer_id
GROUP BY c.customer_unique_id	
HAVING COUNT(*) >= 9;

SELECT
    COUNT(*) FILTER (WHERE customer_unique_id IS NULL)                 AS null_rows,
    COUNT(*) FILTER (WHERE TRIM(customer_unique_id) = '')              AS empty_rows,
    COUNT(*) FILTER (WHERE TRIM(customer_unique_id) <> customer_unique_id) AS padded_rows,
    MIN(LENGTH(customer_unique_id))                                    AS min_len,
    MAX(LENGTH(customer_unique_id))                                    AS max_len
FROM bronze.customers;
-- ============================================================
-- customer_unique_id PROFILING (bronze.customers)
-- ============================================================
-- Checks: NULL, empty string, leading/trailing spaces, length,
--         distinct count, orders-per-person distribution.
--
-- Result:
--   Total rows ................ 99,441
--   Distinct customer_id ...... 99,441 (unique per order)
--   Distinct customer_unique_id 96,096
--   NULL ...................... 0
--   Empty strings ............. 0
--   Leading/trailing spaces ... 0
--   Length (min / max) ........ 32 / 32 (consistent)
--
-- Orders per person (customer_unique_id):
--   1 order  : 93,099 people
--   2 orders :  2,745
--   3 orders :    203
--   4 orders :     30
--   5 orders :      8
--   6 orders :      6
--   7 orders :      3
--   9 orders :      1
--   17 orders:      1
--   Repeat customers: 2,997 (about 3.1% of 96,096)
--   Check: 99,441 rows - 96,096 people = 3,345 repeat-order rows.
--
-- Review items (not errors):
--   Two people have unusually many orders:
--     3e43e610...  9 orders  (2017-09-18 to 2018-02-27)
--     8d50f5ea... 17 orders  (2017-05-15 to 2018-08-20)
--   Orders are spread over several months, so this is not a
--   duplicate load. Possible reasons (hypothesis only): reseller,
--   business buyer or shared account. Cannot be confirmed
--   from the data alone.
--
-- Interpretation:
--   customer_id is issued per order; customer_unique_id identifies
--   the person. Repeats in customer_unique_id are expected by design.
--
-- Decision:
--   Keep raw values unchanged in Bronze. No deduplication.
--   In Silver keep both columns: use customer_id to join to orders
--   and customer_unique_id to count real customers.
--
-- Status: Closed
-- ============================================================
SELECT 
	customer_zip_code_prefix	
FROM bronze.customers;


SELECT
	COUNT(DISTINCT(customer_zip_code_prefix))
FROM bronze.customers;
-- 14994--

SELECT
	COUNT(*) FILTER (WHERE customer_zip_code_prefix = '') AS null_rows,
	COUNT(*) FILTER (WHERE customer_zip_code_prefix IS NULL) AS empty_rows,
	COUNT(*) FILTER (WHERE TRIM(customer_zip_code_prefix) <> customer_zip_code_prefix) as padded_rows,
	MAX(LENGTH(customer_zip_code_prefix)) AS max_length,
	MIN(LENGTH(customer_zip_code_prefix)) AS min_length	
FROM bronze.customers;

---0	0	0	5	5--

SELECT
	 customer_zip_code_prefix,
	 COUNT(*) AS code_count
FROM bronze.customers
GROUP BY customer_zip_code_prefix
ORDER BY code_count DESC;


SELECT COUNT(*)
FROM bronze.customers
WHERE customer_zip_code_prefix !~ '^[0-9]{5}$';



SELECT customer_city FROM bronze.customers;



SELECT
	COUNT(*) FILTER (WHERE customer_city = '') AS null_rows,
	COUNT(*) FILTER (WHERE customer_city IS NULL) AS empty_rows,
	COUNT(*) FILTER (WHERE TRIM(customer_city) <> customer_city) as padded_rows	
FROM bronze.customers;


SELECT 
	customer_unique_id,
	customer_city,
	COUNT(*)
FROM bronze.customers
GROUP BY customer_unique_id,customer_city
HAVING COUNT(*) >= 9

/*
"8d50f5eadf50201ccdcedfb9e2ac8455"	"sao paulo"	17
"3e43e6105506432c953e165fb2acf44c"	"praia grande"	9
*/


SELECT
	 customer_city,
	 customer_zip_code_prefix,
	 COUNT(*) AS code_count
FROM bronze.customers
GROUP BY customer_zip_code_prefix,customer_city
ORDER BY code_count DESC;

/*
"rio de janeiro"	"22790"	142
"niteroi"	"24220"	124
"rio de janeiro"	"22793"	121
"niteroi"	"24230"	117
"rio de janeiro"	"22775"	110
"vila velha"	"29101"	101

*/
