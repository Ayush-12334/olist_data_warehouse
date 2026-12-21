
-- ============================================================
-- SILVER.SILVER_PRODUCTS: TABLE, LOAD PROCEDURE, VALIDATION PROCEDURE
-- Source: bronze.products, bronze.product_category_name_translation
--         (both unchanged by this script)
-- Depends on: silver.silver_order_items (validation only)
-- Run order: load_order_items, load_products, validate_products
-- ============================================================

CREATE SCHEMA IF NOT EXISTS silver;

CREATE TABLE IF NOT EXISTS silver.silver_products (
    product_id                  TEXT PRIMARY KEY,
    product_category_name       TEXT,
    product_name_length         INTEGER,   -- Bronze: product_name_lenght (misspelled)
    product_description_length  INTEGER,   -- Bronze: product_description_lenght (misspelled)
    product_photos_qty          INTEGER,
    product_weight_g            INTEGER,
    product_length_cm           INTEGER,
    product_height_cm           INTEGER,
    product_width_cm            INTEGER,
    is_catalog_info_missing     INTEGER,   -- category, name, description or photos missing
    is_weight_zero              INTEGER,   -- weight is 0 g
    is_dimensions_missing       INTEGER,   -- weight, length, height or width missing
    is_category_untranslated    INTEGER    -- category has no row in the translation table
);

-- ============================================================
-- 1. LOAD PROCEDURE
-- ============================================================
CREATE OR REPLACE PROCEDURE silver.load_products()
LANGUAGE plpgsql
AS $$
DECLARE
    v_bronze BIGINT;
    v_silver BIGINT;
BEGIN
    TRUNCATE TABLE silver.silver_products;

    INSERT INTO silver.silver_products (
        product_id,
        product_category_name,
        product_name_length,
        product_description_length,
        product_photos_qty,
        product_weight_g,
        product_length_cm,
        product_height_cm,
        product_width_cm,
        is_catalog_info_missing,
        is_weight_zero,
        is_dimensions_missing,
        is_category_untranslated
    )
    WITH cleaned AS (
        SELECT
            TRIM(product_id)                                            AS product_id,
            product_category_name                                       AS category_raw,
            NULLIF(TRIM(product_category_name), '')                     AS category,
            NULLIF(TRIM(product_name_lenght), '')::INTEGER              AS name_len,
            NULLIF(TRIM(product_description_lenght), '')::INTEGER       AS desc_len,
            NULLIF(TRIM(product_photos_qty), '')::INTEGER               AS photos,
            NULLIF(TRIM(product_weight_g), '')::INTEGER                 AS weight_g,
            NULLIF(TRIM(product_length_cm), '')::INTEGER                AS length_cm,
            NULLIF(TRIM(product_height_cm), '')::INTEGER                AS height_cm,
            NULLIF(TRIM(product_width_cm), '')::INTEGER                 AS width_cm
        FROM bronze.products
    )
    SELECT
        c.product_id,
        c.category,
        c.name_len,
        c.desc_len,
        c.photos,
        c.weight_g,
        c.length_cm,
        c.height_cm,
        c.width_cm,

        -- Flag 1: the catalogue fields are missing (they are NULL together in Bronze)
        CASE
            WHEN c.category IS NULL OR c.name_len IS NULL
              OR c.desc_len IS NULL OR c.photos IS NULL
            THEN 1 ELSE 0
        END,

        -- Flag 2: a physical product cannot weigh 0 g
        CASE WHEN c.weight_g = 0 THEN 1 ELSE 0 END,

        -- Flag 3: no weight or dimensions
        CASE
            WHEN c.weight_g IS NULL OR c.length_cm IS NULL
              OR c.height_cm IS NULL OR c.width_cm IS NULL
            THEN 1 ELSE 0
        END,

        -- Flag 4: category exists but has no translation (matched as in profiling)
        CASE
            WHEN c.category_raw IS NOT NULL
             AND NOT EXISTS (
                 SELECT 1
                 FROM bronze.product_category_name_translation t
                 WHERE t.product_category_name = c.category_raw
             )
            THEN 1 ELSE 0
        END
    FROM cleaned c;

    SELECT COUNT(*) INTO v_bronze FROM bronze.products;
    SELECT COUNT(*) INTO v_silver FROM silver.silver_products;

    IF v_bronze <> v_silver THEN
        RAISE EXCEPTION 'Row count mismatch: bronze=%, silver=%', v_bronze, v_silver;
    END IF;

    RAISE NOTICE 'silver.silver_products loaded: % rows', v_silver;
END;
$$;

-- ============================================================
-- 2. VALIDATION PROCEDURE
-- Expected values come from the bronze.products profiling report.
-- They fit the current Olist extract only.
-- ============================================================
CREATE OR REPLACE PROCEDURE silver.validate_products()
LANGUAGE plpgsql
AS $$
DECLARE
    v_bronze    BIGINT;
    v_failures  INTEGER := 0;
    r           RECORD;
BEGIN
    SELECT COUNT(*) INTO v_bronze FROM bronze.products;

    FOR r IN
        WITH s AS (
            SELECT
                COUNT(*)                                                      AS total_rows,
                COUNT(DISTINCT product_id)                                    AS distinct_ids,
                COUNT(DISTINCT product_category_name)                         AS distinct_categories,
                COUNT(*) FILTER (WHERE product_category_name IS NULL)         AS null_category,
                COUNT(*) FILTER (WHERE product_name_length IS NULL)           AS null_name_len,
                COUNT(*) FILTER (WHERE product_description_length IS NULL)    AS null_desc_len,
                COUNT(*) FILTER (WHERE product_photos_qty IS NULL)            AS null_photos,
                COUNT(*) FILTER (WHERE product_weight_g IS NULL)              AS null_weight,
                COUNT(*) FILTER (WHERE product_length_cm IS NULL)             AS null_length,
                COUNT(*) FILTER (WHERE product_height_cm IS NULL)             AS null_height,
                COUNT(*) FILTER (WHERE product_width_cm IS NULL)              AS null_width,
                MAX(product_weight_g)                                         AS max_weight,
                MIN(product_weight_g)                                         AS min_weight,
                MAX(product_description_length)                               AS max_desc,
                MIN(product_description_length)                               AS min_desc,
                MAX(product_name_length)                                      AS max_name,
                MIN(product_name_length)                                      AS min_name,
                MAX(product_photos_qty)                                       AS max_photos,
                MIN(product_photos_qty)                                       AS min_photos,
                MAX(product_length_cm)                                        AS max_length,
                MIN(product_length_cm)                                        AS min_length,
                MAX(product_height_cm)                                        AS max_height,
                MIN(product_height_cm)                                        AS min_height,
                MAX(product_width_cm)                                         AS max_width,
                MIN(product_width_cm)                                         AS min_width,
                COUNT(*) FILTER (WHERE product_name_length < 0
                                    OR product_description_length < 0
                                    OR product_photos_qty < 0
                                    OR product_weight_g < 0
                                    OR product_length_cm < 0
                                    OR product_height_cm < 0
                                    OR product_width_cm < 0)                  AS negative_values,
                COUNT(*) FILTER (WHERE product_category_name
                                       <> LOWER(product_category_name))       AS category_not_lower,
                COALESCE(SUM(is_catalog_info_missing), 0)                     AS flag_catalog,
                COALESCE(SUM(is_weight_zero), 0)                              AS flag_weight_zero,
                COALESCE(SUM(is_dimensions_missing), 0)                       AS flag_dimensions,
                COALESCE(SUM(is_category_untranslated), 0)                    AS flag_untranslated
            FROM silver.silver_products
        ),
        orphans AS (
            SELECT COUNT(*) AS items_without_product
            FROM silver.silver_order_items oi
            LEFT JOIN silver.silver_products sp ON sp.product_id = oi.product_id
            WHERE sp.product_id IS NULL
        )
        SELECT c.check_name, c.actual, c.expected
        FROM s
        CROSS JOIN orphans
        CROSS JOIN LATERAL (VALUES
            ('row count equals bronze',         s.total_rows::NUMERIC,          v_bronze::NUMERIC),
            ('total rows',                      s.total_rows::NUMERIC,          32951::NUMERIC),
            ('distinct product_id',             s.distinct_ids::NUMERIC,        32951::NUMERIC),
            ('distinct categories',             s.distinct_categories::NUMERIC, 73::NUMERIC),
            ('NULL category',                   s.null_category::NUMERIC,       610::NUMERIC),
            ('NULL name length',                s.null_name_len::NUMERIC,       610::NUMERIC),
            ('NULL description length',         s.null_desc_len::NUMERIC,       610::NUMERIC),
            ('NULL photos qty',                 s.null_photos::NUMERIC,         610::NUMERIC),
            ('NULL weight',                     s.null_weight::NUMERIC,         2::NUMERIC),
            ('NULL length',                     s.null_length::NUMERIC,         2::NUMERIC),
            ('NULL height',                     s.null_height::NUMERIC,         2::NUMERIC),
            ('NULL width',                      s.null_width::NUMERIC,          2::NUMERIC),
            ('max weight',                      s.max_weight::NUMERIC,          40425::NUMERIC),
            ('min weight',                      s.min_weight::NUMERIC,          0::NUMERIC),
            ('max description length',          s.max_desc::NUMERIC,            3992::NUMERIC),
            ('min description length',          s.min_desc::NUMERIC,            4::NUMERIC),
            ('max name length',                 s.max_name::NUMERIC,            76::NUMERIC),
            ('min name length',                 s.min_name::NUMERIC,            5::NUMERIC),
            ('max photos',                      s.max_photos::NUMERIC,          20::NUMERIC),
            ('min photos',                      s.min_photos::NUMERIC,          1::NUMERIC),
            ('max length cm',                   s.max_length::NUMERIC,          105::NUMERIC),
            ('min length cm',                   s.min_length::NUMERIC,          7::NUMERIC),
            ('max height cm',                   s.max_height::NUMERIC,          105::NUMERIC),
            ('min height cm',                   s.min_height::NUMERIC,          2::NUMERIC),
            ('max width cm',                    s.max_width::NUMERIC,           118::NUMERIC),
            ('min width cm',                    s.min_width::NUMERIC,           6::NUMERIC),
            ('negative values',                 s.negative_values::NUMERIC,     0::NUMERIC),
            ('category not lowercase',          s.category_not_lower::NUMERIC,  0::NUMERIC),
            ('flag: catalog info missing',      s.flag_catalog::NUMERIC,        610::NUMERIC),
            ('flag: weight is zero',            s.flag_weight_zero::NUMERIC,    4::NUMERIC),
            ('flag: dimensions missing',        s.flag_dimensions::NUMERIC,     2::NUMERIC),
            ('flag: category untranslated',     s.flag_untranslated::NUMERIC,   13::NUMERIC),
            ('silver items without a product',  orphans.items_without_product::NUMERIC, 0::NUMERIC)
        ) AS c(check_name, actual, expected)
    LOOP
        IF r.actual = r.expected THEN
            RAISE NOTICE 'PASS | % | actual=% expected=%', r.check_name, r.actual, r.expected;
        ELSE
            RAISE WARNING 'FAIL | % | actual=% expected=%', r.check_name, r.actual, r.expected;
            v_failures := v_failures + 1;
        END IF;
    END LOOP;

    IF v_failures > 0 THEN
        RAISE EXCEPTION 'silver_products validation failed: % check(s)', v_failures;
    END IF;

    RAISE NOTICE 'silver_products validation passed';
END;
$$;

-- ============================================================
-- RUN ORDER
-- ============================================================
-- CALL silver.load_order_items();
-- CALL silver.load_products();
-- CALL silver.validate_products();