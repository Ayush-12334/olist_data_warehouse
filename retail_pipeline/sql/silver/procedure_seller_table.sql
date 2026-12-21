-- ============================================================
-- SILVER.SILVER_SELLERS: TABLE, LOAD PROCEDURE, VALIDATION PROCEDURE
-- Source: bronze.sellers (unchanged by this script)
-- Depends on: silver.silver_customers (state flag), silver.silver_order_items (validation)
-- Run order: load_orders, load_customers, load_order_items, load_sellers, validate_sellers
-- ============================================================

CREATE EXTENSION IF NOT EXISTS unaccent;
CREATE SCHEMA IF NOT EXISTS silver;

CREATE TABLE IF NOT EXISTS silver.silver_sellers (
    seller_id                 TEXT PRIMARY KEY,
    seller_zip_code_prefix    CHAR(5),
    seller_city               TEXT,
    seller_state              CHAR(2),
    is_city_suspicious        INTEGER,
    is_state_zip_mismatch     INTEGER
);

-- ============================================================
-- 1. LOAD PROCEDURE
-- ============================================================
CREATE OR REPLACE PROCEDURE silver.load_sellers()
LANGUAGE plpgsql
AS $$
DECLARE
    v_bronze    BIGINT;
    v_silver    BIGINT;
    v_customers BIGINT;
BEGIN
    -- The state flag compares sellers with customers, so customers must be loaded first.
    SELECT COUNT(*) INTO v_customers FROM silver.silver_customers;
    IF v_customers = 0 THEN
        RAISE EXCEPTION 'silver.silver_customers is empty. Run silver.load_customers() first.';
    END IF;

    TRUNCATE TABLE silver.silver_sellers;

    INSERT INTO silver.silver_sellers (
        seller_id,
        seller_zip_code_prefix,
        seller_city,
        seller_state,
        is_city_suspicious,
        is_state_zip_mismatch
    )
    WITH cleaned_input AS (
        SELECT
            TRIM(seller_id)                AS seller_id,
            TRIM(seller_zip_code_prefix)   AS zip,
            TRIM(seller_city)              AS city_raw,      -- kept as typed, used for the flag
            UPPER(TRIM(seller_state))      AS state
        FROM bronze.sellers
    ),
    ref AS (
        -- One state per zip prefix, taken from customers (profiling found 0 conflicts there)
        SELECT
            customer_zip_code_prefix::TEXT  AS zip,
            MIN(customer_state::TEXT)       AS state
        FROM silver.silver_customers
        GROUP BY 1
    )
    SELECT
        c.seller_id,
        c.zip,
        LOWER(UNACCENT(c.city_raw))        AS seller_city,
        c.state,

        -- Flag 1: special characters, or a state code typed at the end of the city.
        -- Calculated on the ORIGINAL city text, before accents are removed.
        CASE
            WHEN c.city_raw ~ '[/,\\()@´0-9]'
              OR c.city_raw ~ '(^|[ /-])(ac|al|ap|am|ba|ce|df|es|go|ma|mt|ms|mg|pa|pb|pr|pe|pi|rj|rn|rs|ro|rr|sc|sp|se|to)$'
            THEN 1 ELSE 0
        END                                AS is_city_suspicious,

        -- Flag 2: the customers' state for the same zip prefix is different.
        CASE
            WHEN r.state IS NOT NULL AND r.state <> c.state THEN 1 ELSE 0
        END                                AS is_state_zip_mismatch
    FROM cleaned_input c
    LEFT JOIN ref r ON r.zip = c.zip;

    SELECT COUNT(*) INTO v_bronze FROM bronze.sellers;
    SELECT COUNT(*) INTO v_silver FROM silver.silver_sellers;

    IF v_bronze <> v_silver THEN
        RAISE EXCEPTION 'Row count mismatch: bronze=%, silver=%', v_bronze, v_silver;
    END IF;

    RAISE NOTICE 'silver.silver_sellers loaded: % rows', v_silver;
END;
$$;

-- ============================================================
-- 2. VALIDATION PROCEDURE
-- Expected values come from the bronze.sellers profiling report.
-- They fit the current Olist extract only.
-- ============================================================
CREATE OR REPLACE PROCEDURE silver.validate_sellers()
LANGUAGE plpgsql
AS $$
DECLARE
    v_bronze    BIGINT;
    v_failures  INTEGER := 0;
    r           RECORD;
BEGIN
    SELECT COUNT(*) INTO v_bronze FROM bronze.sellers;

    FOR r IN
        WITH s AS (
            SELECT
                COUNT(*)                                             AS total_rows,
                COUNT(DISTINCT seller_id)                            AS distinct_ids,
                COUNT(DISTINCT seller_zip_code_prefix)               AS distinct_zips,
                COUNT(DISTINCT seller_city)                          AS distinct_cities,
                COUNT(DISTINCT seller_state)                         AS distinct_states,
                COUNT(*) FILTER (WHERE seller_id IS NULL
                                    OR seller_zip_code_prefix IS NULL
                                    OR seller_city IS NULL
                                    OR seller_state IS NULL)         AS null_values,
                COUNT(*) FILTER (WHERE seller_zip_code_prefix::TEXT !~ '^[0-9]{5}$')  AS bad_zip,
                COUNT(*) FILTER (WHERE seller_state::TEXT !~ '^[A-Z]{2}$')            AS bad_state,
                COUNT(*) FILTER (WHERE seller_city <> LOWER(seller_city))             AS city_not_lower,
                COALESCE(SUM(is_city_suspicious), 0)                 AS flag_city,
                COALESCE(SUM(is_state_zip_mismatch), 0)              AS flag_state
            FROM silver.silver_sellers
        ),
        orphans AS (
            SELECT COUNT(*) AS items_without_seller
            FROM silver.silver_order_items oi
            LEFT JOIN silver.silver_sellers ss ON ss.seller_id = oi.seller_id
            WHERE ss.seller_id IS NULL
        )
        SELECT c.check_name, c.actual, c.expected
        FROM s
        CROSS JOIN orphans
        CROSS JOIN LATERAL (VALUES
            ('row count equals bronze',          s.total_rows::NUMERIC,           v_bronze::NUMERIC),
            ('total rows',                       s.total_rows::NUMERIC,           3095::NUMERIC),
            ('distinct seller_id',               s.distinct_ids::NUMERIC,         3095::NUMERIC),
            ('distinct zip prefixes',            s.distinct_zips::NUMERIC,        2246::NUMERIC),
            ('distinct cities (cleaned)',        s.distinct_cities::NUMERIC,      610::NUMERIC),
            ('distinct states',                  s.distinct_states::NUMERIC,      23::NUMERIC),
            ('NULL values',                      s.null_values::NUMERIC,          0::NUMERIC),
            ('zip not 5 digits',                 s.bad_zip::NUMERIC,              0::NUMERIC),
            ('state not 2 uppercase letters',    s.bad_state::NUMERIC,            0::NUMERIC),
            ('city not lowercase',               s.city_not_lower::NUMERIC,       0::NUMERIC),
            ('flag: city suspicious',            s.flag_city::NUMERIC,            36::NUMERIC),
            ('flag: state-zip mismatch',         s.flag_state::NUMERIC,           35::NUMERIC),
            ('silver items without a seller',    orphans.items_without_seller::NUMERIC, 0::NUMERIC)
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
        RAISE EXCEPTION 'silver_sellers validation failed: % check(s)', v_failures;
    END IF;

    RAISE NOTICE 'silver_sellers validation passed';
END;
$$;

-- ============================================================
-- RUN ORDER
-- ============================================================
-- CALL silver.load_orders();
-- CALL silver.load_customers();
-- CALL silver.load_order_items();
-- CALL silver.load_sellers();
-- CALL silver.validate_sellers();