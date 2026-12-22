SELECT
    COUNT(*)                                       AS total_rows,
    COUNT(DISTINCT product_category_name)          AS distinct_pt,
    COUNT(DISTINCT product_category_name_english)  AS distinct_en
FROM bronze.product_category_name_translation;
--71	71	71


SELECT c.col,
       COUNT(*) FILTER (WHERE c.val IS NULL)            AS null_rows,
       COUNT(*) FILTER (WHERE TRIM(c.val) = '')         AS empty_rows,
       COUNT(*) FILTER (WHERE c.val <> TRIM(c.val))     AS padded_rows,
       MIN(LENGTH(c.val))                               AS min_len,
       MAX(LENGTH(c.val))                               AS max_len
FROM bronze.product_category_name_translation t
CROSS JOIN LATERAL(
VALUES
('product_category_name'       ,     t.product_category_name),
('product_category_name_english' ,	t.product_category_name_english)

) AS c(col,val)
GROUP BY c.col;
/*
"product_category_name_english"	0	0	0	3	39
"product_category_name"	0	0	0	3	
*/

-- Portuguese names: lowercase words joined by underscores, optional trailing digit
SELECT product_category_name
FROM bronze.product_category_name_translation
WHERE product_category_name !~ '^[a-z]+(_[a-z]+)*(_[0-9]+)?$';
--0

-- English names: same pattern, so any other character shows up
SELECT product_category_name_english
FROM bronze.product_category_name_translation
WHERE product_category_name_english !~ '^[a-z]+(_[a-z]+)*(_[0-9]+)?$';
--0

SELECT
    COUNT(DISTINCT product_category_name_english)                AS distinct_raw,
    COUNT(DISTINCT LOWER(TRIM(product_category_name_english)))   AS distinct_lower
FROM bronze.product_category_name_translation;

--71	71


-- 5a. Categories in products with no translation (profiling already found 2 / 13 products)
SELECT p.product_category_name, COUNT(*) AS products
FROM bronze.products p
LEFT JOIN bronze.product_category_name_translation t
       ON t.product_category_name = p.product_category_name
WHERE p.product_category_name IS NOT NULL
  AND t.product_category_name IS NULL
GROUP BY 1 ORDER BY 2 DESC;
/*
"portateis_cozinha_e_preparadores_de_alimentos"	10
"pc_gamer"	3
*/
-- 5b. Translations that no product uses
SELECT t.product_category_name, t.product_category_name_english
FROM bronze.product_category_name_translation t
LEFT JOIN bronze.products p
       ON p.product_category_name = t.product_category_name
WHERE p.product_category_name IS NULL;

-- return zero

-- 5c. Coverage in numbers
SELECT
    COUNT(DISTINCT p.product_category_name)                                   AS categories_in_products,
    COUNT(DISTINCT p.product_category_name) FILTER (WHERE t.product_category_name IS NOT NULL) AS translated,
    COUNT(DISTINCT p.product_category_name) FILTER (WHERE t.product_category_name IS NULL)     AS untranslated
FROM bronze.products p
LEFT JOIN bronze.product_category_name_translation t
       ON t.product_category_name = p.product_category_name
WHERE p.product_category_name IS NOT NULL;
----73	71	2



SELECT product_category_name, product_category_name_english
FROM bronze.product_category_name_translation
ORDER BY product_category_name;