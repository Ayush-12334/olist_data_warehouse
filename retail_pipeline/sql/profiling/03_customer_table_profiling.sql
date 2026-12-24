
SELECT * FROM bronze.customers
CREATE EXTENSION IF NOT EXISTS unaccent;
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



-- Not all lowercase
SELECT COUNT(*) FROM bronze.customers
WHERE customer_city <> LOWER(customer_city);


-- Distinct counts: raw vs normalised (a gap means inconsistent spelling)
SELECT
    COUNT(DISTINCT customer_city)                  AS distinct_raw,
    COUNT(DISTINCT LOWER(TRIM(customer_city)))     AS distinct_lower,
    COUNT(DISTINCT UNACCENT(LOWER(TRIM(customer_city)))) AS distinct_unaccented
FROM bronze.customers;

/*
4119	4119	4119
*/

-- Characters other than letters, spaces, apostrophes, hyphens
SELECT customer_city, COUNT(*) FROM bronze.customers
WHERE customer_city ~ '[^a-z '' -]'
GROUP BY customer_city ORDER BY 2 DESC LIMIT 20;
/*
"quilometro 14 do mutum"	1
*/

-- Top cities by rows
SELECT customer_city, COUNT(*) FROM bronze.customers
GROUP BY customer_city ORDER BY 2 DESC LIMIT 10;
/*
"sao paulo"	15540
"rio de janeiro"	6882
"belo horizonte"	2773
"brasilia"	2131
"curitiba"	1521
"campinas"	1444
"porto alegre"	1379
"salvador"	1245
"guarulhos"	1189
"sao bernardo do campo"	938

*/


SELECT customer_zip_code_prefix, COUNT(DISTINCT customer_city) AS cities
FROM bronze.customers
GROUP BY 1 
HAVING COUNT(DISTINCT customer_city) > 1
ORDER BY cities DESC LIMIT 20;
/*
"45816"	3
"06810"	2
"06813"	2
"06814"	2
"06823"	2
"06824"	2
"06826"	2
"06835"	2
"13450"	2
"13453"	2
"13454"	2
"13806"	2
"13820"	2
"13910"	2
"15650"	2
"15720"	2
"23970"	2
"28695"	2
"36576"	2
"37530"	2
*/


SELECT customer_zip_code_prefix, customer_city, COUNT(*)
FROM bronze.customers
WHERE customer_zip_code_prefix IN ('45816','06810','13450')
-- ============================================================
-- customer_city PROFILING (bronze.customers)
-- ============================================================
-- Result:
--   NULL / empty / padded ........ ___ / ___ / ___
--   Not lowercase ................ ___
--   Distinct (raw/lower/unaccent)  4,119 / 4,119 / 4,119
--     -> no case, space or accent variants
--   Unexpected characters ........ 1 value: "quilometro 14 do mutum" (1 row)
--     -> contains digits; review, not error
--   Top cities: sao paulo 15,540 | rio de janeiro 6,882 |
--     belo horizonte 2,773 | brasilia 2,131 | curitiba 1,521
--   Repeat buyers: 17 orders (sao paulo), 9 orders (praia grande),
--     each in a single city
--
-- Review item:
--   Zip prefixes mapped to more than one city: ___ prefixes
--   (e.g. 45816 -> 3 cities; many others -> 2). Spelling is clean,
--   so likely genuine neighbouring municipalities (hypothesis,
--   not confirmed from the data alone).
--
-- Decision:
--   Keep raw values in Bronze. In Silver apply TRIM and LOWER
--   (no effect expected). No city correction.
--   Do not treat zip prefix as a key for city.
--
-- Status: Closed once the blanks are filled
-- ============================================================GROUP BY 1,2 ORDER BY 1, 3 DESC;


SELECT customer_state FROM bronze.customers

SELECT DISTINCT(customer_state) FROM bronze.customers
--- total is 27 
SELECT
    COUNT(*) FILTER (WHERE customer_state IS NULL)                  AS null_rows,
    COUNT(*) FILTER (WHERE TRIM(customer_state) = '')               AS empty_rows,
    COUNT(*) FILTER (WHERE TRIM(customer_state) <> customer_state)  AS padded_rows
FROM bronze.customers;



SELECT COUNT(*) FROM bronze.customers
WHERE customer_state !~ '^[A-Z]{2}$';

SELECT customer_state, COUNT(*) FROM bronze.customers
WHERE customer_state NOT IN (
 'AC','AL','AP','AM','BA','CE','DF','ES','GO','MA','MT','MS','MG',
 'PA','PB','PR','PE','PI','RJ','RN','RS','RO','RR','SC','SP','SE','TO')
GROUP BY 1;

SELECT customer_state, COUNT(*) AS customers,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
FROM bronze.customers
GROUP BY 1 ORDER BY 2 DESC;

/*
"SP"	41746	41.98
"RJ"	12852	12.92
"MG"	11635	11.70
"RS"	5466	5.50
"PR"	5045	5.07
"SC"	3637	3.66
"BA"	3380	3.40
"DF"	2140	2.15
"ES"	2033	2.04
"GO"	2020	2.03
"PE"	1652	1.66
"CE"	1336	1.34
"PA"	975	0.98
"MT"	907	0.91
"MA"	747	0.75
"MS"	715	0.72
"PB"	536	0.54
"PI"	495	0.50
"RN"	485	0.49
"AL"	413	0.42
"SE"	350	0.35
"TO"	280	0.28
"RO"	253	0.25
"AM"	148	0.15
"AC"	81	0.08
"AP"	68	0.07
"RR"	46	0.05
*/

SELECT customer_city, COUNT(DISTINCT customer_state) AS states
FROM bronze.customers
GROUP BY 1 HAVING COUNT(DISTINCT customer_state) > 1
ORDER BY 2 DESC;

SELECT customer_zip_code_prefix, COUNT(DISTINCT customer_state)
FROM bronze.customers
GROUP BY 1 HAVING COUNT(DISTINCT customer_state) > 1;
--result zero row  affected 