-- ============================================================
-- SILVER.SILVER_ORDERS: TABLE, LOAD PROCEDURE, VALIDATION PROCEDURE
-- Source: bronze.orders (unchanged by this script)
-- ============================================================

CREATE SCHEMA IF NOT EXISTS silver;

-- The table gains a column compared with the first version,
-- so it is rebuilt. It is fully reloaded by silver.load_orders().
DROP TABLE IF EXISTS silver.silver_orders;

CREATE TABLE silver.silver_orders (
    order_id                          TEXT PRIMARY KEY,
    customer_id                       TEXT,
    order_status                      TEXT,
    order_purchase_timestamp          TIMESTAMP,
    order_approved_at                 TIMESTAMP,
    order_delivered_carrier_date      TIMESTAMP,
    order_delivered_customer_date     TIMESTAMP,
    order_estimated_delivery_date     TIMESTAMP,

    -- Data-quality flags (1 = condition true). Flags are independent.
    is_approval_missing_for_delivered INTEGER,
    is_carrier_date_missing           INTEGER,
    is_customer_date_missing          INTEGER,
    is_carrier_before_purchase        INTEGER,
    is_carrier_before_approval        INTEGER,
    is_delivered_before_carrier       INTEGER
);


-- ============================================================
-- LOAD PROCEDURE
-- Full reload: trim, lowercase status, empty string -> NULL, cast,
-- flag. Missing timestamps stay NULL. Nothing is corrected.
-- Fails and rolls back if Bronze and Silver row counts differ.
-- ============================================================
CREATE OR REPLACE PROCEDURE silver.load_orders()
LANGUAGE plpgsql
AS $$
DECLARE
    v_bronze BIGINT;
    v_silver BIGINT;
BEGIN
    TRUNCATE TABLE silver.silver_orders;

    INSERT INTO silver.silver_orders (
        order_id, customer_id, order_status,
        order_purchase_timestamp, order_approved_at,
        order_delivered_carrier_date, order_delivered_customer_date,
        order_estimated_delivery_date,
        is_approval_missing_for_delivered,
        is_carrier_date_missing,
        is_customer_date_missing,
        is_carrier_before_purchase,
        is_carrier_before_approval,
        is_delivered_before_carrier
    )
    WITH cleaned AS (
        SELECT
            TRIM(order_id)                                             AS order_id,
            TRIM(customer_id)                                          AS customer_id,
            LOWER(TRIM(order_status))                                  AS order_status,
            NULLIF(TRIM(order_purchase_timestamp), '')::TIMESTAMP      AS order_purchase_timestamp,
            NULLIF(TRIM(order_approved_at), '')::TIMESTAMP             AS order_approved_at,
            NULLIF(TRIM(order_delivered_carrier_date), '')::TIMESTAMP  AS order_delivered_carrier_date,
            NULLIF(TRIM(order_delivered_customer_date), '')::TIMESTAMP AS order_delivered_customer_date,
            NULLIF(TRIM(order_estimated_delivery_date), '')::TIMESTAMP AS order_estimated_delivery_date
        FROM bronze.orders
    )
    SELECT
        order_id, customer_id, order_status,
        order_purchase_timestamp, order_approved_at,
        order_delivered_carrier_date, order_delivered_customer_date,
        order_estimated_delivery_date,

        CASE WHEN order_status = 'delivered' AND order_approved_at IS NULL
             THEN 1 ELSE 0 END,
        CASE WHEN order_status = 'delivered' AND order_delivered_carrier_date IS NULL
             THEN 1 ELSE 0 END,
        CASE WHEN order_status = 'delivered' AND order_delivered_customer_date IS NULL
             THEN 1 ELSE 0 END,
        CASE WHEN order_delivered_carrier_date < order_purchase_timestamp
             THEN 1 ELSE 0 END,
        CASE WHEN order_delivered_carrier_date < order_approved_at
             THEN 1 ELSE 0 END,
        CASE WHEN order_delivered_customer_date < order_delivered_carrier_date
             THEN 1 ELSE 0 END
    FROM cleaned;

    SELECT COUNT(*) INTO v_bronze FROM bronze.orders;
    SELECT COUNT(*) INTO v_silver FROM silver.silver_orders;

    IF v_bronze <> v_silver THEN
        RAISE EXCEPTION 'Row count mismatch: bronze=%, silver=%', v_bronze, v_silver;
    END IF;

    RAISE NOTICE 'silver.silver_orders loaded: % rows', v_silver;
END;
$$;


-- ============================================================
-- VALIDATION PROCEDURE
-- Compares the loaded Silver table with the Bronze profiling results.
-- The expected values are the figures documented in the profiling
-- report (they describe the current Olist extract).
-- Raises an exception if any check fails.
-- ============================================================
CREATE OR REPLACE PROCEDURE silver.validate_orders()
LANGUAGE plpgsql
AS $$
DECLARE
    r          RECORD;
    v_bronze   BIGINT;
    v_failures INTEGER := 0;
BEGIN
    SELECT COUNT(*) INTO v_bronze FROM bronze.orders;

    FOR r IN
        WITH s AS (
            SELECT
                COUNT(*)                                            AS total_rows,
                COUNT(DISTINCT order_id)                            AS distinct_orders,
                COUNT(*) FILTER (WHERE order_status NOT IN (
                    'approved','created','processing','invoiced',
                    'unavailable','canceled','shipped','delivered'
                ) OR order_status IS NULL)                          AS bad_status,
                COUNT(*) FILTER (WHERE order_approved_at IS NULL)   AS null_approved,
                COUNT(*) FILTER (WHERE order_delivered_carrier_date IS NULL)  AS null_carrier,
                COUNT(*) FILTER (WHERE order_delivered_customer_date IS NULL) AS null_customer,
                COALESCE(SUM(is_approval_missing_for_delivered), 0) AS f_approval,
                COALESCE(SUM(is_carrier_date_missing), 0)           AS f_carrier_missing,
                COALESCE(SUM(is_customer_date_missing), 0)          AS f_customer_missing,
                COALESCE(SUM(is_carrier_before_purchase), 0)        AS f_carrier_purchase,
                COALESCE(SUM(is_carrier_before_approval), 0)        AS f_carrier_approval,
                COALESCE(SUM(is_delivered_before_carrier), 0)       AS f_delivered_carrier
            FROM silver.silver_orders
        )
        SELECT c.check_name, c.actual, c.expected
        FROM s
        CROSS JOIN LATERAL (VALUES
            ('row count equals bronze',            s.total_rows,         v_bronze),
            ('order_id is unique',                 s.distinct_orders,    s.total_rows),
            ('total orders',                       s.total_rows,         99441::BIGINT),
            ('unexpected or NULL status',          s.bad_status,         0::BIGINT),
            ('NULL order_approved_at',             s.null_approved,      160::BIGINT),
            ('NULL carrier date',                  s.null_carrier,       1783::BIGINT),
            ('NULL customer delivery date',        s.null_customer,      2965::BIGINT),
            ('flag: approval missing (delivered)', s.f_approval,         14::BIGINT),
            ('flag: carrier missing (delivered)',  s.f_carrier_missing,  2::BIGINT),
            ('flag: customer date missing (deliv)',s.f_customer_missing, 8::BIGINT),
            ('flag: carrier before purchase',      s.f_carrier_purchase, 166::BIGINT),
            ('flag: carrier before approval',      s.f_carrier_approval, 1359::BIGINT),
            ('flag: delivered before carrier',     s.f_delivered_carrier,23::BIGINT)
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
        RAISE EXCEPTION 'silver.silver_orders validation failed: % check(s)', v_failures;
    END IF;

    RAISE NOTICE 'silver.silver_orders validation passed';
END;
$$;


-- ============================================================
-- RUN ORDER
-- ============================================================
-- CALL silver.load_orders();
-- CALL silver.validate_orders();
