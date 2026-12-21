/*
===============================================================================
Olist | BRONZE.PRODUCTS — DATA PROFILING
===============================================================================

Purpose
-------
Profile the raw product table before building the Silver layer.

Source tables
-------------
bronze.products
bronze.order_items
bronze.product_category_name_translation

Checks
------
1. Product ID completeness, uniqueness, format and referential integrity.
2. Category completeness, spelling, translation coverage and distribution.
3. Numeric columns (stored as TEXT): completeness, format, range, zero values.
4. Missing-value pattern across columns and its effect on sold items.
5. Physical plausibility (weight and dimensions).

Notes
-----
- Read-only against Bronze. Nothing is updated or corrected.
- Unusual values are review items, not automatically errors.
- All numeric columns are TEXT in Bronze, so every comparison or MIN/MAX is
  done AFTER casting to a number. MAX(text) sorts alphabetically ("99" > "118").
- Source column names product_name_lenght and product_description_lenght are
  misspelled in the raw data. They are kept as-is in Bronze.
- Results are recorded as "-- Result:" comments under each query.
===============================================================================
*/


-- ============================================================================
-- 1. TABLE OVERVIEW
-- ============================================================================

SELECT COUNT(*) AS total_rows
FROM bronze.products;
-- Result: 32,951


-- ============================================================================
-- 2. PRODUCT_ID
-- Expected: non-null, non-empty, unique, 32 lowercase alphanumeric characters.
-- ============================================================================

-- 2.1 Missing values, spaces and length range
SELECT
    COUNT(*) FILTER (WHERE product_id IS NULL)                AS null_rows,
    COUNT(*) FILTER (WHERE product_id = '')                   AS empty_rows,
    COUNT(*) FILTER (WHERE product_id <> TRIM(product_id))    AS padded_rows,
    MIN(LENGTH(product_id))                                   AS min_length,
    MAX(LENGTH(product_id))                                   AS max_length
FROM bronze.products;
-- Result: 0 / 0 / 0 / 32 / 32

-- 2.2 Row count versus distinct IDs
SELECT
    COUNT(*)                     AS total_rows,
    COUNT(DISTINCT product_id)   AS distinct_ids
FROM bronze.products;
-- Result: 32,951 / 32,951 (product_id is unique)

-- 2.3 IDs that are not exactly 32 lowercase letters or digits
SELECT COUNT(*) AS invalid_format_rows
FROM bronze.products
WHERE product_id !~ '^[a-z0-9]{32}$';
-- Result: ___ (expected 0; run and record)

-- 2.4 Order items whose product has no matching product row
SELECT COUNT(*) AS orphan_order_item_rows
FROM bronze.order_items AS oi
LEFT JOIN bronze.products AS p
    ON p.product_id = oi.product_id
WHERE p.product_id IS NULL;
-- Result: 0

-- 2.5 Products that are not referenced by any order item
SELECT COUNT(*) AS products_without_items
FROM bronze.products AS p
LEFT JOIN bronze.order_items AS oi
    ON oi.product_id = p.product_id
WHERE oi.product_id IS NULL;
-- Result: 0 (all 32,951 products appear in order_items)


-- ============================================================================
-- 3. PRODUCT_CATEGORY_NAME
-- Expected: lowercase words joined by underscores. NULL allowed (documented).
-- ============================================================================

-- 3.1 Completeness, spaces and distinct count
SELECT
    COUNT(*) FILTER (WHERE product_category_name IS NULL)                              AS null_rows,
    COUNT(*) FILTER (WHERE product_category_name = '')                                 AS empty_rows,
    COUNT(*) FILTER (WHERE product_category_name <> TRIM(product_category_name))       AS padded_rows,
    COUNT(DISTINCT product_category_name)                                              AS distinct_categories
FROM bronze.products;
-- Result: 610 / 0 / 0 / 73 (the distinct count ignores NULL)

-- 3.2 Spelling variants (a gap would mean case or space variants)
SELECT
    COUNT(DISTINCT product_category_name)                AS distinct_raw,
    COUNT(DISTINCT LOWER(TRIM(product_category_name)))   AS distinct_lowercase
FROM bronze.products;
-- Result: 73 / 73 (no variants)

-- 3.3 Values that do not match "lowercase words joined by underscores"
SELECT
    product_category_name,
    COUNT(*) AS row_count
FROM bronze.products
WHERE product_category_name !~ '^[a-z]+(_[a-z]+)*$'
GROUP BY product_category_name
ORDER BY row_count DESC;
-- Result: eletrodomesticos_2 (90), casa_conforto_2 (5)
-- Both end in a digit and have translations, so they are valid category names.

-- 3.4 Categories with no translation
SELECT
    p.product_category_name,
    COUNT(*) AS product_count
FROM bronze.products AS p
LEFT JOIN bronze.product_category_name_translation AS t
    ON t.product_category_name = p.product_category_name
WHERE p.product_category_name IS NOT NULL
  AND t.product_category_name IS NULL
GROUP BY p.product_category_name
ORDER BY product_count DESC;
-- Result: portateis_cozinha_e_preparadores_de_alimentos (10), pc_gamer (3)
--         = 2 categories, 13 products

-- 3.5 Largest categories
SELECT
    product_category_name,
    COUNT(*) AS product_count
FROM bronze.products
GROUP BY product_category_name
ORDER BY product_count DESC
LIMIT 10;
-- Result: cama_mesa_banho 3,029 | esporte_lazer 2,867 | moveis_decoracao 2,657 |
--   beleza_saude 2,444 | utilidades_domesticas 2,335 | automotivo 1,900 |
--   informatica_acessorios 1,639 | brinquedos 1,411 | relogios_presentes 1,329 |
--   telefonia 1,134 (the NULL group is not shown here)


-- ============================================================================
-- 4. NUMERIC COLUMNS (all stored as TEXT)
-- product_name_lenght, product_description_lenght, product_photos_qty,
-- product_weight_g, product_length_cm, product_height_cm, product_width_cm
-- ============================================================================

-- 4.1 One summary query for all seven columns
SELECT
    c.col,
    COUNT(*) FILTER (WHERE c.val IS NULL)                      AS null_rows,
    COUNT(*) FILTER (WHERE c.val = '')                         AS empty_rows,
    COUNT(*) FILTER (WHERE c.val <> TRIM(c.val))               AS padded_rows,
    COUNT(*) FILTER (WHERE c.val !~ '^[0-9]+$')                AS non_integer_rows,
    COUNT(*) FILTER (WHERE c.val = '0')                        AS zero_rows,
    MIN(c.val::INTEGER) FILTER (WHERE c.val ~ '^[0-9]+$')      AS min_value,
    MAX(c.val::INTEGER) FILTER (WHERE c.val ~ '^[0-9]+$')      AS max_value
FROM bronze.products AS p
CROSS JOIN LATERAL (VALUES
    ('product_name_lenght',        p.product_name_lenght),
    ('product_description_lenght', p.product_description_lenght),
    ('product_photos_qty',         p.product_photos_qty),
    ('product_weight_g',           p.product_weight_g),
    ('product_length_cm',          p.product_length_cm),
    ('product_height_cm',          p.product_height_cm),
    ('product_width_cm',           p.product_width_cm)
) AS c(col, val)
GROUP BY c.col
ORDER BY c.col;
-- Result (null / empty / padded / non-integer / zero / min / max):
--   product_description_lenght   610 / 0 / 0 / 0 / 0 / 4 / 3,992
--   product_height_cm              2 / 0 / 0 / 0 / 0 / 2 / 105
--   product_length_cm              2 / 0 / 0 / 0 / 0 / 7 / 105
--   product_name_lenght          610 / 0 / 0 / 0 / 0 / 5 / 76
--   product_photos_qty           610 / 0 / 0 / 0 / 0 / 1 / 20
--   product_weight_g               2 / 0 / 0 / 0 / 4 / 0 / 40,425
--   product_width_cm               2 / 0 / 0 / 0 / 0 / 6 / 118
-- No empty, padded or non-integer values. No negative values (all values are
-- plain digits).

-- 4.2 Photo counts: which values exist?
SELECT DISTINCT product_photos_qty::INTEGER AS photos
FROM bronze.products
WHERE product_photos_qty IS NOT NULL
ORDER BY photos;
-- Result: 1 to 15 and 17 to 20 (no product has exactly 16 photos)

-- 4.3 The product with the most photos
SELECT *
FROM bronze.products
WHERE product_photos_qty = '20';
-- Result: 1 product (brinquedos, name length 62, description length 679,
--   weight 8,900 g, 32 x 49 x 34 cm). Review item, not an error.

-- 4.4 Distinct values and average (for context)
SELECT
    COUNT(DISTINCT product_weight_g)                           AS distinct_weights,
    COUNT(DISTINCT product_height_cm)                          AS distinct_heights,
    COUNT(DISTINCT product_width_cm)                           AS distinct_widths,
    ROUND(AVG(product_width_cm::NUMERIC), 2)                   AS avg_width
FROM bronze.products
WHERE product_width_cm ~ '^[0-9]+$';
-- Result (recorded separately earlier): weight 2,204 | height 102 | width 95
--   | average width 23.20


-- ============================================================================
-- 5. MISSING-VALUE PATTERN
-- ============================================================================

-- 5.1 Which columns are NULL together?
SELECT
    (product_category_name IS NULL)        AS category_null,
    (product_name_lenght IS NULL)          AS name_length_null,
    (product_description_lenght IS NULL)   AS description_length_null,
    (product_photos_qty IS NULL)           AS photos_null,
    (product_weight_g IS NULL)             AS weight_null,
    COUNT(*)                               AS products
FROM bronze.products
GROUP BY 1, 2, 3, 4, 5
ORDER BY products DESC;
-- Result:
--   no NULLs in these columns ........................ 32,340
--   category + name + description + photos NULL ....... 609
--   those four AND weight NULL ........................ 1
--   only weight NULL .................................. 1
-- So 610 products (609 + 1) have no category, name length, description length
-- or photo count. They are NULL together, which suggests an incomplete
-- catalogue entry (hypothesis; the cause cannot be confirmed from the data).

-- 5.2 How many sold items come from those 610 products?
SELECT COUNT(*) AS items_from_products_without_category
FROM bronze.order_items AS oi
JOIN bronze.products AS p
    ON p.product_id = oi.product_id
WHERE p.product_category_name IS NULL;
-- Result: 1,603 items (1.42% of 112,650)

-- 5.3 Do the 2 products with no weight also lack all dimensions?
SELECT COUNT(*) AS products_without_weight_and_dimensions
FROM bronze.products
WHERE product_weight_g IS NULL
  AND product_length_cm IS NULL
  AND product_height_cm IS NULL
  AND product_width_cm IS NULL;
-- Result: ___ (expected 2; run and record)

-- 5.4 Inspect the 2 products with no weight
SELECT *
FROM bronze.products
WHERE product_weight_g IS NULL;
-- Result: 2 rows. One is a "bebes" product (name length 60, description
--   length 865) and the other has every column empty
--   (product_id 5eb564652db742ff8f28759cd8d2652a).


-- ============================================================================
-- 6. PHYSICAL PLAUSIBILITY
-- ============================================================================

-- 6.1 Zero weight and very heavy products
SELECT
    product_id,
    product_category_name,
    product_weight_g
FROM bronze.products
WHERE product_weight_g::INTEGER = 0
   OR product_weight_g::INTEGER > 30000
ORDER BY product_weight_g::INTEGER DESC;
-- Result: 5 rows, all category cama_mesa_banho
--   26644690fde745fc4654719c3904e1db  40,425 g (the heaviest product)
--   81781c0fed9fe1ad6e8c81fca1e1cb08  0 g
--   8038040ee2a71048d4bdbbdc985b69ab  0 g
--   36ba42dd187055e1fbe943b2d11430ca  0 g
--   e673e90efa65a5409ff4196c038bb5af  0 g
-- A product cannot weigh 0 g, but the data cannot explain why. Review item.

-- 6.2 Unrealistic width values
SELECT product_width_cm
FROM bronze.products
WHERE product_width_cm ~ '^[0-9]+$'
  AND (product_width_cm::INTEGER > 1000 OR product_width_cm::INTEGER = 0);
-- Result: 0 rows


-- ============================================================================
-- 7. SUMMARY OF RESULTS
-- ============================================================================
-- Rows / distinct product_id ............ 32,951 / 32,951
-- Orphan items / products never sold .... 0 / 0
-- Distinct categories ................... 73 (610 products have none)
-- Categories ending in a digit .......... 2 (95 products), valid
-- Categories with no translation ........ 2 (13 products)
-- Products with incomplete catalogue .... 610 (1.85%), 1,603 sold items (1.42%)
-- Products with no weight/dimensions .... 2
-- Products with weight 0 g .............. 4 (all cama_mesa_banho)
-- Heaviest product ...................... 40,425 g
-- Ranges: name length 5-76 | description 4-3,992 | photos 1-20 |
--         length 7-105 cm | height 2-105 cm | width 6-118 cm
--
-- Decision: keep raw values in Bronze. Silver trims, converts the numeric
-- columns to INTEGER, keeps NULL as NULL, renames the two misspelled columns
-- and adds four flags. No value is corrected.

-- ============================================================================
-- END OF PROFILING SCRIPT
-- ============================================================================