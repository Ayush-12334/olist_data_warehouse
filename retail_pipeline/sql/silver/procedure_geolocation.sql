CREATE SCHEMA IF NOT EXISTS silver;
CREATE EXTENSION IF NOT EXISTS unaccent;

DROP TABLE IF EXISTS silver.silver_geolocation;
CREATE TABLE silver.silver_geolocation (
    geolocation_row_id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    geolocation_zip_code_prefix CHAR(5),
    geolocation_lat             NUMERIC,
    geolocation_lng             NUMERIC,
    geolocation_city            TEXT,
    geolocation_state           CHAR(2),
    is_outside_brazil           INTEGER,
    is_city_suspicious          INTEGER
);

DROP TABLE IF EXISTS silver.silver_geolocation_zip;
CREATE TABLE silver.silver_geolocation_zip (
    zip_code_prefix CHAR(5) PRIMARY KEY,
    lat             NUMERIC,
    lng             NUMERIC,
    city            TEXT,
    state           CHAR(2)
);


-- ============================================================
-- LOAD PROCEDURE
-- ============================================================
CREATE OR REPLACE PROCEDURE silver.load_geolocation()
LANGUAGE plpgsql
AS $$
DECLARE
    v_bronze BIGINT;
    v_silver BIGINT;
    v_zips   BIGINT;
BEGIN
    TRUNCATE TABLE silver.silver_geolocation RESTART IDENTITY;
    TRUNCATE TABLE silver.silver_geolocation_zip;

    INSERT INTO silver.silver_geolocation (
        geolocation_zip_code_prefix, geolocation_lat, geolocation_lng,
        geolocation_city, geolocation_state,
        is_outside_brazil, is_city_suspicious
    )
    SELECT
        TRIM(geolocation_zip_code_prefix),
        TRIM(geolocation_lat)::NUMERIC,
        TRIM(geolocation_lng)::NUMERIC,
        REGEXP_REPLACE(LOWER(unaccent(TRIM(geolocation_city))), '\s+', ' ', 'g'),
        UPPER(TRIM(geolocation_state)),
        CASE WHEN TRIM(geolocation_lat)::NUMERIC NOT BETWEEN -34 AND 5.5
               OR TRIM(geolocation_lng)::NUMERIC NOT BETWEEN -74 AND -28.5
             THEN 1 ELSE 0 END,
        CASE WHEN TRIM(geolocation_city) !~ '^[[:alpha:] .''-]+$'
             THEN 1 ELSE 0 END
    FROM bronze.geolocation;

    INSERT INTO silver.silver_geolocation_zip (zip_code_prefix, lat, lng, city, state)
    SELECT
        geolocation_zip_code_prefix,
        (PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY geolocation_lat))::NUMERIC,
        (PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY geolocation_lng))::NUMERIC,
        MODE() WITHIN GROUP (ORDER BY geolocation_city),
        MODE() WITHIN GROUP (ORDER BY geolocation_state)
    FROM silver.silver_geolocation
    WHERE is_outside_brazil = 0
    GROUP BY geolocation_zip_code_prefix;

    SELECT COUNT(*) INTO v_bronze FROM bronze.geolocation;
    SELECT COUNT(*) INTO v_silver FROM silver.silver_geolocation;
    SELECT COUNT(*) INTO v_zips   FROM silver.silver_geolocation_zip;

    IF v_bronze <> v_silver THEN
        RAISE EXCEPTION 'Row count mismatch: bronze=%, silver=%', v_bronze, v_silver;
    END IF;

    RAISE NOTICE 'silver.silver_geolocation loaded: % rows', v_silver;
    RAISE NOTICE 'silver.silver_geolocation_zip loaded: % rows', v_zips;
END;
$$;


-- ============================================================
-- VALIDATION PROCEDURE
-- ============================================================
CREATE OR REPLACE PROCEDURE silver.validate_geolocation()
LANGUAGE plpgsql
AS $$
DECLARE
    r          RECORD;
    v_bronze   BIGINT;
    v_failures INTEGER := 0;
BEGIN
    SELECT COUNT(*) INTO v_bronze FROM bronze.geolocation;

    FOR r IN
        WITH s AS (
            SELECT
                COUNT(*)                                    AS total_rows,
                COUNT(DISTINCT geolocation_zip_code_prefix) AS zips,
                COUNT(DISTINCT geolocation_zip_code_prefix)
                    FILTER (WHERE is_outside_brazil = 0)    AS zips_inside,
                COUNT(DISTINCT geolocation_state)           AS states,
                COUNT(*) FILTER (WHERE geolocation_zip_code_prefix IS NULL
                                    OR geolocation_lat IS NULL OR geolocation_lng IS NULL
                                    OR geolocation_city IS NULL OR geolocation_state IS NULL) AS null_values,
                COUNT(*) FILTER (WHERE TRIM(geolocation_zip_code_prefix) = ''
                                    OR TRIM(geolocation_city) = ''
                                    OR TRIM(geolocation_state) = '')     AS empty_values,
                COUNT(*) FILTER (WHERE geolocation_city <> unaccent(geolocation_city)) AS accented,
                COUNT(*) FILTER (WHERE geolocation_state NOT IN (
                    'AC','AL','AP','AM','BA','CE','DF','ES','GO','MA','MT','MS','MG',
                    'PA','PB','PR','PE','PI','RJ','RN','RS','RO','RR','SC','SP','SE','TO')) AS invalid_code,
                COUNT(*) FILTER (WHERE geolocation_zip_code_prefix !~ '^[0-9]{5}$') AS bad_zip,
                COUNT(*) FILTER (WHERE geolocation_state !~ '^[A-Z]{2}$')           AS bad_state,
                COUNT(*) FILTER (WHERE geolocation_city <> LOWER(geolocation_city)) AS not_lower,
                COUNT(*) FILTER (WHERE geolocation_city ~ '\s{2,}')                 AS double_space
            FROM silver.silver_geolocation
        ),
        z AS (
            SELECT COUNT(*) AS lookup_rows FROM silver.silver_geolocation_zip
        )
        SELECT c.check_name, c.actual, c.expected
        FROM s
        CROSS JOIN z
        CROSS JOIN LATERAL (VALUES
            ('row count equals bronze', s.total_rows::NUMERIC,   v_bronze::NUMERIC),
            ('total rows',              s.total_rows::NUMERIC,   1000163::NUMERIC),
            ('distinct zip prefixes',   s.zips::NUMERIC,         19015::NUMERIC),
            ('distinct states',         s.states::NUMERIC,       27::NUMERIC),
            ('NULL values',             s.null_values::NUMERIC,  0::NUMERIC),
            ('empty values',            s.empty_values::NUMERIC, 0::NUMERIC),
            ('city with accents',       s.accented::NUMERIC,     0::NUMERIC),
            ('invalid state code',      s.invalid_code::NUMERIC, 0::NUMERIC),
            ('zip not 5 digits',        s.bad_zip::NUMERIC,      0::NUMERIC),
            ('state not 2 letters',     s.bad_state::NUMERIC,    0::NUMERIC),
            ('city not lowercase',      s.not_lower::NUMERIC,    0::NUMERIC),
            ('city with double spaces', s.double_space::NUMERIC, 0::NUMERIC),
            ('one lookup row per zip',  z.lookup_rows::NUMERIC,  s.zips_inside::NUMERIC)
        ) AS c(check_name, actual, expected)
    LOOP
        IF r.actual = r.expected THEN
            RAISE NOTICE 'PASS | % | actual=% expected=%', r.check_name, r.actual, r.expected;
        ELSE
            RAISE WARNING 'FAIL | % | actual=% expected=%', r.check_name, r.actual, r.expected;
            v_failures := v_failures + 1;
        END IF;
    END LOOP;

    -- Counts not yet recorded in profiling: reported, not asserted
    FOR r IN
        SELECT 'rows outside Brazil box' AS check_name, SUM(is_outside_brazil) AS actual
        FROM silver.silver_geolocation
        UNION ALL
        SELECT 'suspicious city rows', SUM(is_city_suspicious)
        FROM silver.silver_geolocation
        UNION ALL
        SELECT 'extra identical rows in bronze', COALESCE(SUM(n - 1), 0)
        FROM (SELECT COUNT(*) AS n FROM bronze.geolocation g GROUP BY g) d
        UNION ALL
        SELECT 'zips with more than one state', COUNT(*)
        FROM (SELECT geolocation_zip_code_prefix FROM silver.silver_geolocation
              GROUP BY 1 HAVING COUNT(DISTINCT geolocation_state) > 1) m
    LOOP
        RAISE NOTICE 'INFO | % | %', r.check_name, r.actual;
    END LOOP;

    IF v_failures > 0 THEN
        RAISE EXCEPTION 'silver.silver_geolocation validation failed: % check(s)', v_failures;
    END IF;

    RAISE NOTICE 'silver.silver_geolocation validation passed';
END;
$$;
