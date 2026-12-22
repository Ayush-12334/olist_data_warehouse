SELECT*
FROM bronze.order_reviews

SELECT
	COUNT(*) FILTER (WHERE review_id  IS NULL ) AS review_id_null,
	COUNT(*) FILTER  (WHERE review_id='' ) AS review_id_empty,
	COUNT(*) FILTER (WHERE order_id IS NULL) AS order_id_null,
	COUNT(*) FILTER (WHERE order_id = '') AS order_id_empty
FROM bronze.order_reviews;
---0	0	0	0

SELECT
    COUNT(*) FILTER (WHERE review_id <> TRIM(review_id)) AS review_id_spaces,
	COUNT(*) FILTER (WHERE order_id <> TRIM(order_id)) AS order_id_spaces
FROM bronze.order_reviews


SELECT
    COUNT(DISTINCT review_id) AS distinct_review_id,
    COUNT(DISTINCT order_id) AS distinct_order_id
FROM bronze.order_reviews;

--98410	98673
SELECT
    review_id,
	COUNT(*) AS frequency
FROM bronze.order_reviews
GROUP BY review_id
HAVING COUNT(*) > 1
ORDER BY frequency DESC;



SELECT
    COUNT(*) AS duplicate_review_id_groups
FROM (
    SELECT review_id
    FROM bronze.order_reviews
    GROUP BY review_id
    HAVING COUNT(*) > 1
) AS duplicates;
--789


SELECT
    order_id,
    COUNT(*) AS frequency
FROM bronze.order_reviews
GROUP BY order_id
HAVING COUNT(*) > 1
ORDER BY frequency DESC;

SELECT
    r.order_id
FROM bronze.order_reviews AS r
LEFT JOIN bronze.orders AS o
    ON r.order_id = o.order_id
WHERE o.order_id IS NULL;

--0

SELECT
    COUNT(*) AS orphan_order_ids
FROM bronze.order_reviews AS r
LEFT JOIN bronze.orders AS o
    ON r.order_id = o.order_id
WHERE o.order_id IS NULL;
--0

SELECT
    COUNT(*) AS total_orders_with_reviews,
    MAX(review_count) AS max_reviews_per_order,
    MIN(review_count) AS min_reviews_per_order,
    ROUND(AVG(review_count), 2) AS avg_reviews_per_order
FROM (
    SELECT
        order_id,
        COUNT(*) AS review_count
    FROM bronze.order_reviews
    GROUP BY order_id
) AS review_summary;

--98673    3   1    1.01 



-- 1. Total rows (not recorded yet) and the extra rows caused by repeated IDs
SELECT COUNT(*) AS total_rows,
       COUNT(DISTINCT review_id) AS distinct_review_id,
       COUNT(*) - COUNT(DISTINCT review_id) AS extra_rows
FROM bronze.order_reviews;
---99224	98410	814
-- 2. What the repeated review IDs look like
SELECT
    COUNT(*) AS repeated_review_ids,
    COUNT(*) FILTER (WHERE distinct_orders = 1) AS same_order_every_time,
    COUNT(*) FILTER (WHERE distinct_orders > 1) AS different_orders
FROM (
    SELECT review_id,
           COUNT(DISTINCT order_id) AS distinct_orders
    FROM bronze.order_reviews
    GROUP BY review_id
    HAVING COUNT(*) > 1
) t;
--789	0	789

-- 3. Is the pair (review_id, order_id) unique? (the likely key)
SELECT COUNT(*) AS total_rows,
       COUNT(*) - COUNT(DISTINCT (review_id, order_id)) AS repeated_pairs
FROM bronze.order_reviews;
--99224	0

-- 4. Are there fully identical rows?

SELECT COUNT(*) AS identical_row_extras
FROM (
    SELECT COUNT(*) - 1 AS extra
    FROM bronze.order_reviews
    GROUP BY review_id, order_id, review_score,
             review_comment_title, review_comment_message,
             review_creation_date, review_answer_timestamp
    HAVING COUNT(*) > 1
) t;
-- 0
-- 5. Look at a few repeated IDs
SELECT *
FROM bronze.order_reviews
WHERE review_id IN (
    SELECT review_id FROM bronze.order_reviews
    GROUP BY review_id HAVING COUNT(*) > 1 LIMIT 5)
ORDER BY review_id;
/*
"00130cbe1f9d422698c812ed8ded1919"	"dfcdfc43867d1c1381bfaf62d6b9c195"	"1"		"O cartucho ""original HP"" 60XL não é reconhecido pela impressora, consequentemente não funcionou. Além de ter chegado com atraso de mais de 15 dias do previsto. Preciso que seja trocado. "
"00130cbe1f9d422698c812ed8ded1919"	"04a28263e085d399c97ae49e0b477efa"	"1"		"O cartucho ""original HP"" 60XL não é reconhecido pela impressora, consequentemente não funcionou. Além de ter chegado com atraso de mais de 15 dias do previsto. Preciso que seja trocado. "
"0115633a9c298b6a98bcbe4eee75345f"	"78a4201f58af3463bdab842eea4bc801"	"5"		
"0115633a9c298b6a98bcbe4eee75345f"	"0c9850b2c179c1ef60d2855e2751d1fa"	"5"		
"0174caf0ee5964646040cd94e15ac95e"	"f93a732712407c02dce5dd5088d0f47b"	"1"		"Produto entregue dentro de embalagem do fornecedor sem os parafusos de fixação das partes."
"0174caf0ee5964646040cd94e15ac95e"	"74db91e33b4e1fd865356c89a61abf1f"	"1"		"Produto entregue dentro de embalagem do fornecedor sem os parafusos de fixação das partes."
"017808d29fd1f942d97e50184dfb4c13"	"b1461c8882153b5fe68307c46a506e39"	"5"		
"017808d29fd1f942d97e50184dfb4c13"	"8daaa9e99d60fbba579cc1c3e3bfae01"	"5"		
"0254bd905dc677a6078990aad3331a36"	"331b367bdd766f3d1cf518777317b5d9"	"1"		"O pedido consta de 2 produtos e até agora recebi apenas 1 produto, e o que me preocupa é que o status aparece como entregue.
Solicito providências

"
"0254bd905dc677a6078990aad3331a36"	"5bf226cf882c5bf4247f89a97c86f273"	"1"		"O pedido consta de 2 produtos e até agora recebi apenas 1 produto, e o que me preocupa é que o status aparece como entregue.
Solicito providências

"

*/
-- 6. Spread of reviews per order
SELECT review_count, COUNT(*) AS orders
FROM (SELECT order_id, COUNT(*) AS review_count
      FROM bronze.order_reviews GROUP BY order_id) t
GROUP BY review_count ORDER BY review_count;
/*
1	98126
2	543
3	4

*/


-- 7. Orders with no review (derived 768; information only)
SELECT COUNT(*)
FROM bronze.orders o
LEFT JOIN bronze.order_reviews r ON r.order_id = o.order_id
WHERE r.order_id IS NULL;
--786

-- 8. Format of both IDs (expect one length of 32, and 0 invalid)
SELECT LENGTH(order_id)  AS order_id_len,  COUNT(*) FROM bronze.order_reviews GROUP BY 1;
--32	99224

SELECT COUNT(*) FROM bronze.order_reviews
WHERE review_id !~ '^[a-z0-9]{32}$' OR order_id !~ '^[a-z0-9]{32}$';
--    32  99224




SELECT
    COUNT(*) FILTER (WHERE review_score IS NULL)                         AS null_rows,
    COUNT(*) FILTER (WHERE TRIM(review_score) = '')                      AS empty_rows,
    COUNT(*) FILTER (WHERE review_score <> TRIM(review_score))           AS padded_rows,
    COUNT(*) FILTER (WHERE review_score !~ '^[0-9]+$')                   AS non_integer_rows,
    MIN(review_score::INTEGER) FILTER (WHERE review_score ~ '^[0-9]+$')  AS min_score,
    MAX(review_score::INTEGER) FILTER (WHERE review_score ~ '^[0-9]+$')  AS max_score
FROM bronze.order_reviews;
---0	0	0	0	1	5


SELECT review_score,
       COUNT(*) AS reviews,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
FROM bronze.order_reviews
GROUP BY review_score
ORDER BY review_score;

/*
"1"	11424	11.51
"2"	3151	3.18
"3"	8179	8.24
"4"	19142	19.29
"5"	57328	57.78
*/

SELECT c.col,
    COUNT(*) FILTER (WHERE c.val IS NULL)                                AS null_rows,
    COUNT(*) FILTER (WHERE c.val = '')                                   AS empty_rows,
    COUNT(*) FILTER (WHERE c.val <> '' AND c.val ~ '^\s*$')              AS whitespace_only,
    COUNT(*) FILTER (WHERE c.val <> TRIM(c.val))                         AS padded_rows,
    COUNT(*) FILTER (WHERE c.val ~ '[\r\n]')                             AS with_line_breaks,
    COUNT(*) FILTER (WHERE c.val ~ '\S')                                 AS has_text,
    MIN(LENGTH(c.val)) FILTER (WHERE c.val ~ '\S')                       AS min_len,
    MAX(LENGTH(c.val))                                                   AS max_len
FROM bronze.order_reviews r
CROSS JOIN LATERAL (VALUES
    ('review_comment_title',   r.review_comment_title),
    ('review_comment_message', r.review_comment_message)
) AS c(col, val)
GROUP BY c.col;

/*
"review_comment_message"	58247	0	27	8120	3852	40950	1	208
"review_comment_title"	87656	0	2	1998	0	11566	1	26
*/

-- Share of reviews with text, by score (low scores usually have more comments)
SELECT review_score,
       COUNT(*) AS reviews,
       COUNT(*) FILTER (WHERE review_comment_message ~ '\S') AS with_message,
       ROUND(100.0 * COUNT(*) FILTER (WHERE review_comment_message ~ '\S') / COUNT(*), 1) AS pct_with_message
FROM bronze.order_reviews
GROUP BY review_score
ORDER BY review_score;
/*
"1"	11424	8744	76.5
"2"	3151	2145	68.1
"3"	8179	3556	43.5
"4"	19142	5970	31.2
"5"	57328	20535	35.8


*/

-- Text encoding problems (replacement characters and typical broken accents)
/*0	4240	424 */
-- Personal data inside free text (count only, do not print the rows)
SELECT
    COUNT(*) FILTER (WHERE review_comment_message ~* '[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}') AS with_email,
    COUNT(*) FILTER (WHERE review_comment_message ~ '\(?[0-9]{2}\)?[ -]?9?[0-9]{4}[ -]?[0-9]{4}') AS possible_phone
FROM bronze.order_reviews;

--0	3




SELECT COUNT(*) AS broken_accent_rows
FROM bronze.order_reviews
WHERE review_comment_message ~ 'Ã[^A-Za-z\s]';

--zero 


-- Look at the date columns first (check the names and the format)
SELECT review_creation_date, review_answer_timestamp
FROM bronze.order_reviews LIMIT 5;

-- Date columns: completeness and validity
SELECT c.col,
    COUNT(*) FILTER (WHERE c.val IS NULL)                                       AS null_rows,
    COUNT(*) FILTER (WHERE TRIM(c.val) = '')                                    AS empty_rows,
    COUNT(*) FILTER (WHERE c.val <> TRIM(c.val))                                AS padded_rows,
    COUNT(*) FILTER (WHERE c.val !~ '^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$')    AS bad_pattern,
    COUNT(*) FILTER (WHERE c.val IS NOT NULL
                       AND NOT pg_input_is_valid(TRIM(c.val), 'timestamp'))     AS invalid_timestamp
FROM bronze.order_reviews r
CROSS JOIN LATERAL (VALUES
    ('review_creation_date',    r.review_creation_date),
    ('review_answer_timestamp', r.review_answer_timestamp)
) AS c(col, val)
GROUP BY c.col;
/*
"review_answer_timestamp"	0	0	0	0	0
"review_creation_date"	0	0	0	0	0
*/


-- Earliest and latest (run only if the invalid count above is 0)
SELECT MIN(review_creation_date::TIMESTAMP)    AS first_created,
       MAX(review_creation_date::TIMESTAMP)    AS last_created,
       MIN(review_answer_timestamp::TIMESTAMP) AS first_answered,
       MAX(review_answer_timestamp::TIMESTAMP) AS last_answered
FROM bronze.order_reviews;
-- "2016-10-02 00:00:00"	"2018-08-31 00:00:00"	"2016-10-07 18:32:28"	"2018-10-29 12:27:35"
-- Answer earlier than creation (expected 0; any rows are a review item)
SELECT COUNT(*) AS answer_before_creation
FROM bronze.order_reviews
WHERE review_answer_timestamp::TIMESTAMP < review_creation_date::TIMESTAMP;
--0
-- Review created before the order was placed (expected 0)
SELECT COUNT(*) AS review_before_purchase
FROM bronze.order_reviews r
JOIN bronze.orders o ON o.order_id = r.order_id
WHERE r.review_creation_date::TIMESTAMP < o.order_purchase_timestamp::TIMESTAMP;
--74
-- Review created before delivery (information only: the survey may go out before delivery)
SELECT COUNT(*) AS review_before_delivery
FROM bronze.order_reviews r
JOIN bronze.orders o ON o.order_id = r.order_id
WHERE o.order_delivered_customer_date IS NOT NULL
  AND r.review_creation_date::TIMESTAMP < o.order_delivered_customer_date::TIMESTAMP;

--8320 


-- Orders without a review (should be 768 by arithmetic)
SELECT COUNT(*) FROM bronze.orders o
LEFT JOIN bronze.order_reviews r ON r.order_id = o.order_id
WHERE r.order_id IS NULL;
--768
-- IDs: length, padding, format
SELECT LENGTH(review_id) AS len, COUNT(*) FROM bronze.order_reviews GROUP BY 1;
SELECT COUNT(*) FILTER (WHERE review_id <> TRIM(review_id)) AS review_id_padded,
       COUNT(*) FILTER (WHERE order_id  <> TRIM(order_id))  AS order_id_padded,
       COUNT(*) FILTER (WHERE review_id !~ '^[a-z0-9]{32}$' OR order_id !~ '^[a-z0-9]{32}$') AS invalid_format
FROM bronze.order_reviews;
--0	0	0
-- Rows whose review_id is shared across orders (my estimate: 1,603)
SELECT COUNT(*) AS shared_review_rows
FROM bronze.order_reviews
WHERE review_id IN (
    SELECT review_id FROM bronze.order_reviews
    GROUP BY review_id HAVING COUNT(*) > 1);

--1603