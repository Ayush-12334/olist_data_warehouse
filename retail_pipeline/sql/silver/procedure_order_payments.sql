CREATE SCHEMA IF NOT EXISTS silver;

DROP TABLE IF EXISTS silver.silver_order_payments;

CREATE TABLE silver.silver_order_payments (
    order_id                  TEXT,
    payment_sequential        INTEGER,
    payment_type              TEXT,
    payment_installments      INTEGER,
    payment_value             NUMERIC(10,2),

    is_payment_type_undefined INTEGER,
    is_zero_value             INTEGER,
    is_zero_installments      INTEGER,
    is_sequence_gap           INTEGER,
    is_amount_mismatch        INTEGER,
    PRIMARY KEY (order_id, payment_sequential)
);


-- ============================================================
-- LOAD PROCEDURE
-- ============================================================
CREATE OR REPLACE PROCEDURE silver.load_order_payments()
LANGUAGE plpgsql
AS $$
DECLARE
    v_bronze BIGINT;
    v_silver BIGINT;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM silver.silver_orders) THEN
        RAISE EXCEPTION 'silver.silver_orders is empty. Run CALL silver.load_orders() first.';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM silver.silver_order_items) THEN
        RAISE EXCEPTION 'silver.silver_order_items is empty. Run CALL silver.load_order_items() first.';
    END IF;

    TRUNCATE TABLE silver.silver_order_payments;

    INSERT INTO silver.silver_order_payments (
        order_id, payment_sequential, payment_type, payment_installments, payment_value,
        is_payment_type_undefined, is_zero_value, is_zero_installments,
        is_sequence_gap, is_amount_mismatch
    )
    WITH cleaned AS (
        SELECT
            TRIM(order_id)                            AS order_id,
            TRIM(payment_sequential)::INTEGER         AS payment_sequential,
            LOWER(TRIM(payment_type))                 AS payment_type,
            TRIM(payment_installments)::INTEGER       AS payment_installments,
            TRIM(payment_value)::NUMERIC(10,2)        AS payment_value
        FROM bronze.order_payments
    ),
    pay AS (
        SELECT
            order_id,
            SUM(payment_value) AS paid,
            CASE WHEN MIN(payment_sequential) <> 1
                   OR MAX(payment_sequential) <> COUNT(*)
                 THEN 1 ELSE 0 END AS has_gap
        FROM cleaned
        GROUP BY order_id
    ),
    itm AS (
        SELECT order_id, SUM(price + freight_value) AS item_total
        FROM silver.silver_order_items
        GROUP BY order_id
    )
    SELECT
        c.order_id,
        c.payment_sequential,
        c.payment_type,
        c.payment_installments,
        c.payment_value,
        CASE WHEN c.payment_type = 'not_defined' THEN 1 ELSE 0 END,
        CASE WHEN c.payment_value = 0 THEN 1 ELSE 0 END,
        CASE WHEN c.payment_installments = 0 THEN 1 ELSE 0 END,
        p.has_gap,
        CASE WHEN ABS(p.paid - i.item_total) > 0.01 THEN 1 ELSE 0 END
    FROM cleaned c
    JOIN pay p ON p.order_id = c.order_id
    LEFT JOIN itm i ON i.order_id = c.order_id;

    SELECT COUNT(*) INTO v_bronze FROM bronze.order_payments;
    SELECT COUNT(*) INTO v_silver FROM silver.silver_order_payments;

    IF v_bronze <> v_silver THEN
        RAISE EXCEPTION 'Row count mismatch: bronze=%, silver=%', v_bronze, v_silver;
    END IF;

    RAISE NOTICE 'silver.silver_order_payments loaded: % rows', v_silver;
END;
$$;


-- ============================================================
-- VALIDATION PROCEDURE
-- ============================================================
CREATE OR REPLACE PROCEDURE silver.validate_order_payments()
LANGUAGE plpgsql
AS $$
DECLARE
    r          RECORD;
    v_bronze   BIGINT;
    v_failures INTEGER := 0;
BEGIN
    SELECT COUNT(*) INTO v_bronze FROM bronze.order_payments;

    FOR r IN
        WITH s AS (
            SELECT
                COUNT(*)                                     AS total_rows,
                COUNT(DISTINCT order_id)                     AS distinct_orders,
                COUNT(DISTINCT (order_id, payment_sequential)) AS distinct_keys,
                MIN(payment_sequential)                      AS min_seq,
                MAX(payment_sequential)                      AS max_seq,
                MIN(payment_installments)                    AS min_inst,
                MAX(payment_installments)                    AS max_inst,
                MIN(payment_value)                           AS min_value,
                MAX(payment_value)                           AS max_value,
                COUNT(*) FILTER (WHERE payment_type IS NULL
                                    OR payment_installments IS NULL
                                    OR payment_value IS NULL) AS null_values,
                COUNT(*) FILTER (WHERE payment_type = 'credit_card') AS n_credit,
                COUNT(*) FILTER (WHERE payment_type = 'boleto')      AS n_boleto,
                COUNT(*) FILTER (WHERE payment_type = 'voucher')     AS n_voucher,
                COUNT(*) FILTER (WHERE payment_type = 'debit_card')  AS n_debit,
                SUM(is_payment_type_undefined)               AS f_undefined,
                SUM(is_zero_value)                           AS f_zero_value,
                SUM(is_zero_installments)                    AS f_zero_inst,
                COUNT(DISTINCT order_id) FILTER (WHERE is_sequence_gap = 1)    AS gap_orders,
                COUNT(DISTINCT order_id) FILTER (WHERE is_amount_mismatch = 1) AS mismatch_orders
            FROM silver.silver_order_payments
        ),
        orphans AS (
            SELECT COUNT(*) AS n
            FROM silver.silver_order_payments p
            LEFT JOIN silver.silver_orders o ON o.order_id = p.order_id
            WHERE o.order_id IS NULL
        ),
        unpaid AS (
            SELECT COUNT(*) AS n
            FROM silver.silver_orders o
            LEFT JOIN silver.silver_order_payments p ON p.order_id = o.order_id
            WHERE p.order_id IS NULL
        )
        SELECT c.check_name, c.actual, c.expected
        FROM s
        CROSS JOIN orphans
        CROSS JOIN unpaid
        CROSS JOIN LATERAL (VALUES
            ('row count equals bronze',        s.total_rows::NUMERIC,      v_bronze::NUMERIC),
            ('total rows',                     s.total_rows::NUMERIC,      103886::NUMERIC),
            ('distinct orders',                s.distinct_orders::NUMERIC, 99440::NUMERIC),
            ('distinct keys',                  s.distinct_keys::NUMERIC,   103886::NUMERIC),
            ('min payment_sequential',         s.min_seq::NUMERIC,         1::NUMERIC),
            ('max payment_sequential',         s.max_seq::NUMERIC,         29::NUMERIC),
            ('min installments',               s.min_inst::NUMERIC,        0::NUMERIC),
            ('max installments',               s.max_inst::NUMERIC,        24::NUMERIC),
            ('min payment_value',              s.min_value::NUMERIC,       0::NUMERIC),
            ('max payment_value',              s.max_value::NUMERIC,       13664.08::NUMERIC),
            ('NULL type/installments/value',   s.null_values::NUMERIC,     0::NUMERIC),
            ('credit_card payments',           s.n_credit::NUMERIC,        76795::NUMERIC),
            ('boleto payments',                s.n_boleto::NUMERIC,        19784::NUMERIC),
            ('voucher payments',               s.n_voucher::NUMERIC,       5775::NUMERIC),
            ('debit_card payments',            s.n_debit::NUMERIC,         1529::NUMERIC),
            ('flag: undefined payment type',   s.f_undefined::NUMERIC,     3::NUMERIC),
            ('flag: zero value',               s.f_zero_value::NUMERIC,    9::NUMERIC),
            ('flag: zero installments',        s.f_zero_inst::NUMERIC,     2::NUMERIC),
            ('orders with a sequence gap',     s.gap_orders::NUMERIC,      80::NUMERIC),
            ('orders with amount mismatch',    s.mismatch_orders::NUMERIC, 303::NUMERIC),
            ('payments without a silver order', orphans.n::NUMERIC,        0::NUMERIC),
            ('silver orders without payment',  unpaid.n::NUMERIC,          1::NUMERIC)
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
        RAISE EXCEPTION 'silver.silver_order_payments validation failed: % check(s)', v_failures;
    END IF;

    RAISE NOTICE 'silver.silver_order_payments validation passed';
END;
$$;

CALL silver.load_orders();
CALL silver.load_order_items();
CALL silver.load_order_payments();
CALL silver.validate_order_payments();

 

