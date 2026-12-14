

CREATE SCHEMA IF NOT EXISTS silver;

DROP TABLE IF EXISTS silver.silver_order_items;

CREATE TABLE silver.silver_order_items (
    order_id                     TEXT,
    order_item_id                INTEGER,
    product_id                   TEXT,
    seller_id                    TEXT,
    shipping_limit_date          TIMESTAMP,
    price                        NUMERIC(10,2),
    freight_value                NUMERIC(10,2),

    is_shipping_date_suspicious  INTEGER,
    is_free_shipping             INTEGER,
    PRIMARY KEY (order_id, order_item_id)
);


-- ============================================================
-- LOAD PROCEDURE
-- ============================================================
CREATE OR REPLACE PROCEDURE silver.load_order_items()
LANGUAGE plpgsql
AS $$
DECLARE
    v_orders BIGINT;
    v_bronze BIGINT;
    v_silver BIGINT;
BEGIN
    SELECT COUNT(*) INTO v_orders FROM silver.silver_orders;
    IF v_orders = 0 THEN
        RAISE EXCEPTION 'silver.silver_orders is empty. Run CALL silver.load_orders() first.';
    END IF;

    TRUNCATE TABLE silver.silver_order_items;

    INSERT INTO silver.silver_order_items (
        order_id,
        order_item_id,
        product_id,
        seller_id,
        shipping_limit_date,
        price,
        freight_value,
        is_shipping_date_suspicious,
        is_free_shipping
    )
    WITH cleaned AS (
        SELECT
            TRIM(order_id)                                   AS order_id,
            TRIM(order_item_id)::INTEGER                     AS order_item_id,
            TRIM(product_id)                                 AS product_id,
            TRIM(seller_id)                                  AS seller_id,
            NULLIF(TRIM(shipping_limit_date), '')::TIMESTAMP AS shipping_limit_date,
            TRIM(price)::NUMERIC(10,2)                       AS price,
            TRIM(freight_value)::NUMERIC(10,2)               AS freight_value
        FROM bronze.order_items
    )
    SELECT
        c.order_id,
        c.order_item_id,
        c.product_id,
        c.seller_id,
        c.shipping_limit_date,
        c.price,
        c.freight_value,
        CASE WHEN c.shipping_limit_date > o.order_purchase_timestamp + INTERVAL '365 days'
             THEN 1 ELSE 0 END AS is_shipping_date_suspicious,
        CASE WHEN c.freight_value = 0
             THEN 1 ELSE 0 END AS is_free_shipping
    FROM cleaned c
    LEFT JOIN silver.silver_orders o
           ON o.order_id = c.order_id;

    SELECT COUNT(*) INTO v_bronze FROM bronze.order_items;
    SELECT COUNT(*) INTO v_silver FROM silver.silver_order_items;

    IF v_bronze <> v_silver THEN
        RAISE EXCEPTION 'Row count mismatch: bronze=%, silver=%', v_bronze, v_silver;
    END IF;

    RAISE NOTICE 'silver.silver_order_items loaded: % rows', v_silver;
END;
$$;


-- ============================================================
-- VALIDATION PROCEDURE
-- ============================================================
CREATE OR REPLACE PROCEDURE silver.validate_order_items()
LANGUAGE plpgsql
AS $$
DECLARE
    r          RECORD;
    v_bronze   BIGINT;
    v_failures INTEGER := 0;
BEGIN
    SELECT COUNT(*) INTO v_bronze FROM bronze.order_items;

    FOR r IN
        WITH s AS (
            SELECT
                COUNT(*)                                       AS total_rows,
                COUNT(DISTINCT order_id)                       AS distinct_orders,
                COUNT(DISTINCT product_id)                     AS distinct_products,
                MAX(order_item_id)                             AS max_item_no,
                MIN(price)                                     AS min_price,
                MAX(price)                                     AS max_price,
                MIN(freight_value)                             AS min_freight,
                MAX(freight_value)                             AS max_freight,
                COUNT(*) FILTER (WHERE shipping_limit_date IS NULL
                                    OR price IS NULL 
                                    OR freight_value IS NULL)  AS null_values,
                COUNT(*) FILTER (WHERE price <= 0)             AS non_positive_price,
                COUNT(*) FILTER (WHERE freight_value < 0)      AS negative_freight,
                COALESCE(SUM(is_shipping_date_suspicious), 0)  AS f_suspicious_date,
                COALESCE(SUM(is_free_shipping), 0)             AS f_free_shipping
            FROM silver.silver_order_items
        ),
        orphans AS (
            SELECT COUNT(*) AS orphan_items
            FROM silver.silver_order_items i
            LEFT JOIN silver.silver_orders o ON o.order_id = i.order_id
            WHERE o.order_id IS NULL
        ),
        multi AS (
            SELECT COUNT(*) AS multi_item_orders
            FROM (
                SELECT order_id
                FROM silver.silver_order_items
                GROUP BY order_id
                HAVING COUNT(*) > 1
            ) m
        )
        SELECT c.check_name, c.actual, c.expected
        FROM s
        CROSS JOIN orphans
        CROSS JOIN multi
        CROSS JOIN LATERAL (VALUES
            ('row count equals bronze',        s.total_rows::NUMERIC,            v_bronze::NUMERIC),
            ('total rows',                     s.total_rows::NUMERIC,            112650::NUMERIC),
            ('distinct orders',                s.distinct_orders::NUMERIC,       98666::NUMERIC),
            ('distinct products',              s.distinct_products::NUMERIC,     32951::NUMERIC),
            ('multi-item orders',              multi.multi_item_orders::NUMERIC, 9803::NUMERIC),
            ('max order_item_id',              s.max_item_no::NUMERIC,           21::NUMERIC),
            ('min price',                      s.min_price::NUMERIC,             0.85::NUMERIC),
            ('max price',                      s.max_price::NUMERIC,             6735.00::NUMERIC),
            ('max freight_value',              s.max_freight::NUMERIC,           409.68::NUMERIC),
            ('NULL date/price/freight',        s.null_values::NUMERIC,           0::NUMERIC),
            ('price <= 0',                     s.non_positive_price::NUMERIC,    0::NUMERIC),
            ('negative freight',               s.negative_freight::NUMERIC,      0::NUMERIC),
            ('items without a silver order',   orphans.orphan_items::NUMERIC,    0::NUMERIC),
            ('flag: suspicious shipping date', s.f_suspicious_date::NUMERIC,     4::NUMERIC),
            ('flag: free shipping',            s.f_free_shipping::NUMERIC,       383::NUMERIC)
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
        RAISE EXCEPTION 'silver.silver_order_items validation failed: % check(s)', v_failures;
    END IF;

    RAISE NOTICE 'silver.silver_order_items validation passed';
END;
$$;
