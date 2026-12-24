CREATE SCHEMA IF NOT EXISTS silver;

-- Drops and rebuilds the Silver table. Bronze is not changed.
DROP TABLE IF EXISTS silver.silver_order_reviews;

CREATE TABLE silver.silver_order_reviews (
    review_id                       TEXT,
    order_id                        TEXT,
    review_score                    INTEGER,
    review_comment_title            TEXT,
    review_comment_message          TEXT,
    review_creation_date            TIMESTAMP,
    review_answer_timestamp         TIMESTAMP,
    is_review_shared_across_orders  INTEGER,
    is_review_before_purchase       INTEGER,
    PRIMARY KEY (review_id, order_id)
);

-- ============================================================
-- LOAD PROCEDURE
-- ============================================================
CREATE OR REPLACE PROCEDURE silver.load_order_reviews()
LANGUAGE plpgsql
AS $$
DECLARE
    v_bronze BIGINT;
    v_silver BIGINT;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM silver.silver_orders) THEN
        RAISE EXCEPTION 'silver.silver_orders is empty. Run CALL silver.load_orders() first.';
    END IF;

    TRUNCATE TABLE silver.silver_order_reviews;

    INSERT INTO silver.silver_order_reviews
    WITH cleaned AS (
        SELECT
            TRIM(review_id)                     AS review_id,
            TRIM(order_id)                      AS order_id,
            TRIM(review_score)::INTEGER         AS review_score,
            CASE WHEN review_comment_title ~ '\S'
                 THEN BTRIM(review_comment_title, E' \t\r\n') END   AS title,
            CASE WHEN review_comment_message ~ '\S'
                 THEN BTRIM(review_comment_message, E' \t\r\n') END AS message,
            TRIM(review_creation_date)::TIMESTAMP    AS created,
            TRIM(review_answer_timestamp)::TIMESTAMP AS answered
        FROM bronze.order_reviews
    ),
    shared AS (
        SELECT review_id
        FROM cleaned
        GROUP BY review_id
        HAVING COUNT(DISTINCT order_id) > 1
    )
    SELECT
        c.review_id, c.order_id, c.review_score, c.title, c.message,
        c.created, c.answered,
        CASE WHEN s.review_id IS NOT NULL THEN 1 ELSE 0 END,
        CASE WHEN c.created < o.order_purchase_timestamp THEN 1 ELSE 0 END
    FROM cleaned c
    LEFT JOIN shared s ON s.review_id = c.review_id
    LEFT JOIN silver.silver_orders o ON o.order_id = c.order_id;

    SELECT COUNT(*) INTO v_bronze FROM bronze.order_reviews;
    SELECT COUNT(*) INTO v_silver FROM silver.silver_order_reviews;

    IF v_bronze <> v_silver THEN
        RAISE EXCEPTION 'Row count mismatch: bronze=%, silver=%', v_bronze, v_silver;
    END IF;

    RAISE NOTICE 'silver.silver_order_reviews loaded: % rows', v_silver;
END;
$$;

-- ============================================================
-- VALIDATION PROCEDURE
-- ============================================================
CREATE OR REPLACE PROCEDURE silver.validate_order_reviews()
LANGUAGE plpgsql
AS $$
DECLARE
    r          RECORD;
    v_bronze   BIGINT;
    v_failures INTEGER := 0;
BEGIN
    SELECT COUNT(*) INTO v_bronze FROM bronze.order_reviews;

    FOR r IN
        WITH s AS (
            SELECT
                COUNT(*) AS total_rows,
                COUNT(DISTINCT (review_id, order_id)) AS pairs,
                COUNT(DISTINCT review_id) AS reviews,
                COUNT(DISTINCT order_id)  AS orders,
                COUNT(*) FILTER (WHERE review_id IS NULL OR order_id IS NULL) AS null_keys,
                COUNT(*) FILTER (WHERE review_score IS NULL) AS null_score,
                MIN(review_score) AS min_score,
                MAX(review_score) AS max_score,
                COUNT(*) FILTER (WHERE review_score = 1) AS s1,
                COUNT(*) FILTER (WHERE review_score = 2) AS s2,
                COUNT(*) FILTER (WHERE review_score = 3) AS s3,
                COUNT(*) FILTER (WHERE review_score = 4) AS s4,
                COUNT(*) FILTER (WHERE review_score = 5) AS s5,
                COUNT(*) FILTER (WHERE review_creation_date IS NULL
                                    OR review_answer_timestamp IS NULL) AS null_dates,
                MIN(review_creation_date)    AS first_created,
                MAX(review_creation_date)    AS last_created,
                MIN(review_answer_timestamp) AS first_answered,
                MAX(review_answer_timestamp) AS last_answered,
                COUNT(*) FILTER (WHERE review_answer_timestamp < review_creation_date) AS answer_early,
                COUNT(review_comment_message) AS messages,
                COUNT(review_comment_title)   AS titles,
                COUNT(*) - COUNT(review_comment_message) AS null_messages,
                COUNT(*) - COUNT(review_comment_title)   AS null_titles,
                SUM(is_review_shared_across_orders) AS f_shared,
                SUM(is_review_before_purchase)      AS f_early
            FROM silver.silver_order_reviews
        ),
        orphans AS (
            SELECT COUNT(*) AS n
            FROM silver.silver_order_reviews v
            LEFT JOIN silver.silver_orders o ON o.order_id = v.order_id
            WHERE o.order_id IS NULL
        ),
        unreviewed AS (
            SELECT COUNT(*) AS n
            FROM silver.silver_orders o
            LEFT JOIN silver.silver_order_reviews v ON v.order_id = o.order_id
            WHERE v.order_id IS NULL
        )
        SELECT c.check_name, c.actual, c.expected
        FROM s
        CROSS JOIN orphans
        CROSS JOIN unreviewed
        CROSS JOIN LATERAL (VALUES
            ('row count equals bronze', s.total_rows::TEXT, v_bronze::TEXT),
            ('total rows',              s.total_rows::TEXT, '99224'),
            ('distinct key pairs',      s.pairs::TEXT,      '99224'),
            ('distinct review_id',      s.reviews::TEXT,    '98410'),
            ('distinct order_id',       s.orders::TEXT,     '98673'),
            ('NULL keys',               s.null_keys::TEXT,  '0'),
            ('NULL score',              s.null_score::TEXT, '0'),
            ('min score',               s.min_score::TEXT,  '1'),
            ('max score',               s.max_score::TEXT,  '5'),
            ('score 1 count',           s.s1::TEXT,         '11424'),
            ('score 2 count',           s.s2::TEXT,         '3151'),
            ('score 3 count',           s.s3::TEXT,         '8179'),
            ('score 4 count',           s.s4::TEXT,         '19142'),
            ('score 5 count',           s.s5::TEXT,         '57328'),
            ('NULL dates',              s.null_dates::TEXT, '0'),
            ('first creation date',     s.first_created::TEXT,  '2016-10-02 00:00:00'),
            ('last creation date',      s.last_created::TEXT,   '2018-08-31 00:00:00'),
            ('first answer',            s.first_answered::TEXT, '2016-10-07 18:32:28'),
            ('last answer',             s.last_answered::TEXT,  '2018-10-29 12:27:35'),
            ('answer before creation',  s.answer_early::TEXT,   '0'),
            ('messages with text',      s.messages::TEXT,       '40950'),
            ('titles with text',        s.titles::TEXT,         '11566'),
            ('NULL messages',           s.null_messages::TEXT,  '58274'),
            ('NULL titles',             s.null_titles::TEXT,    '87658'),
            ('flag: shared review',     s.f_shared::TEXT,       '1603'),
            ('flag: before purchase',   s.f_early::TEXT,        '74'),
            ('reviews without order',   orphans.n::TEXT,        '0'),
            ('orders without review',   unreviewed.n::TEXT,     '768')
        ) AS c(check_name, actual, expected)
    LOOP
        IF r.actual IS NOT DISTINCT FROM r.expected THEN
            RAISE NOTICE 'PASS | % | actual=% expected=%', r.check_name, r.actual, r.expected;
        ELSE
            RAISE WARNING 'FAIL | % | actual=% expected=%', r.check_name, r.actual, r.expected;
            v_failures := v_failures + 1;
        END IF;
    END LOOP;

    IF v_failures > 0 THEN
        RAISE EXCEPTION 'silver.silver_order_reviews validation failed: % check(s)', v_failures;
    END IF;

    RAISE NOTICE 'silver.silver_order_reviews validation passed';
END;
$$;
