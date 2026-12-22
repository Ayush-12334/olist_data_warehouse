-- ============================================================
-- SILVER.SILVER_PRODUCT_CATEGORY_TRANSLATION:
-- TABLE, LOAD PROCEDURE, VALIDATION PROCEDURE
-- Source: bronze.product_category_name_translation (unchanged by this script)
-- Depends on: silver.silver_products (validation only)
-- Run order: load_products, load_product_category_translation,
--            validate_product_category_translation
-- ============================================================

CREATE SCHEMA IF NOT EXISTS silver;

CREATE TABLE IF NOT EXISTS silver.silver_product_category_translation (
    product_category_name           TEXT PRIMARY KEY,
    product_category_name_english   TEXT NOT NULL
);

-- ============================================================
-- 1. LOAD PROCEDURE
-- ============================================================
CREATE OR REPLACE PROCEDURE silver.load_product_category_translation()
LANGUAGE plpgsql
AS $$
DECLARE
    v_bronze BIGINT;
    v_silver BIGINT;
BEGIN
    TRUNCATE TABLE silver.silver_product_category_translation;

    INSERT INTO silver.silver_product_category_translation (
        product_category_name,
        product_category_name_english
    )
    SELECT
        LOWER(TRIM(product_category_name)),
        LOWER(TRIM(product_category_name_english))
    FROM bronze.product_category_name_translation;

    SELECT COUNT(*) INTO v_bronze FROM bronze.product_category_name_translation;
    SELECT COUNT(*) INTO v_silver FROM silver.silver_product_category_translation;

    IF v_bronze <> v_silver THEN
        RAISE EXCEPTION 'Row count mismatch: bronze=%, silver=%', v_bronze, v_silver;
    END IF;

    RAISE NOTICE 'silver.silver_product_category_translation loaded: % rows', v_silver;
END;
$$;

-- ============================================================
-- 2. VALIDATION PROCEDURE
-- Expected values come from the translation-table profiling report.
-- They fit the current Olist extract only.
-- ============================================================
CREATE OR REPLACE PROCEDURE silver.validate_product_category_translation()
LANGUAGE plpgsql
AS $$
DECLARE
    v_bronze    BIGINT;
    v_failures  INTEGER := 0;
    r           RECORD;
BEGIN
    SELECT COUNT(*) INTO v_bronze FROM bronze.product_category_name_translation;

    FOR r IN
        WITH s AS (
            SELECT
                COUNT(*)                                                         AS total_rows,
                COUNT(DISTINCT product_category_name)                            AS distinct_pt,
                COUNT(DISTINCT product_category_name_english)                    AS distinct_en,
                COUNT(*) FILTER (WHERE product_category_name IS NULL
                                    OR product_category_name_english IS NULL)    AS null_values,
                COUNT(*) FILTER (WHERE product_category_name
                                       !~ '^[a-z]+(_[a-z]+)*(_[0-9]+)?$')       AS bad_pt_format,
                COUNT(*) FILTER (WHERE product_category_name_english
                                       !~ '^[a-z]+(_[a-z]+)*(_[0-9]+)?$')       AS bad_en_format,
                COUNT(*) FILTER (WHERE product_category_name <> LOWER(product_category_name)
                                    OR product_category_name_english
                                       <> LOWER(product_category_name_english)) AS not_lowercase,
                MIN(LENGTH(product_category_name_english))                       AS min_en_len,
                MAX(LENGTH(product_category_name_english))                       AS max_en_len
            FROM silver.silver_product_category_translation
        ),
        untranslated AS (
            SELECT COUNT(DISTINCT sp.product_category_name) AS categories
            FROM silver.silver_products sp
            LEFT JOIN silver.silver_product_category_translation t
                   ON t.product_category_name = sp.product_category_name
            WHERE sp.product_category_name IS NOT NULL
              AND t.product_category_name IS NULL
        ),
        unused AS (
            SELECT COUNT(*) AS translations
            FROM silver.silver_product_category_translation t
            LEFT JOIN (SELECT DISTINCT product_category_name
                       FROM silver.silver_products) sp
                   ON sp.product_category_name = t.product_category_name
            WHERE sp.product_category_name IS NULL
        )
        SELECT c.check_name, c.actual, c.expected
        FROM s
        CROSS JOIN untranslated
        CROSS JOIN unused
        CROSS JOIN LATERAL (VALUES
            ('row count equals bronze',                s.total_rows::NUMERIC,           v_bronze::NUMERIC),
            ('total rows',                             s.total_rows::NUMERIC,           71::NUMERIC),
            ('distinct Portuguese names',              s.distinct_pt::NUMERIC,          71::NUMERIC),
            ('distinct English names',                 s.distinct_en::NUMERIC,          71::NUMERIC),
            ('NULL values',                            s.null_values::NUMERIC,          0::NUMERIC),
            ('Portuguese name format violations',      s.bad_pt_format::NUMERIC,        0::NUMERIC),
            ('English name format violations',         s.bad_en_format::NUMERIC,        0::NUMERIC),
            ('names not lowercase',                    s.not_lowercase::NUMERIC,        0::NUMERIC),
            ('min English name length',                s.min_en_len::NUMERIC,           3::NUMERIC),
            ('max English name length',                s.max_en_len::NUMERIC,           39::NUMERIC),
            ('product categories without translation', untranslated.categories::NUMERIC, 2::NUMERIC),
            ('translations not used by any product',   unused.translations::NUMERIC,    0::NUMERIC)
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
        RAISE EXCEPTION 'silver_product_category_translation validation failed: % check(s)', v_failures;
    END IF;

    RAISE NOTICE 'silver_product_category_translation validation passed';
END;
$$;

-- ============================================================
-- RUN ORDER
-- ============================================================
-- CALL silver.load_products();
-- CALL silver.load_product_category_translation();
-- CALL silver.validate_product_category_translation();