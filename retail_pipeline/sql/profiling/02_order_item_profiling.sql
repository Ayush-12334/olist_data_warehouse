    -- ============================================================================
    -- TABLE OVERVIEW
    -- ============================================================================
    SELECT *
    FROM bronze.order_items;


    -- ============================================================================
    -- 1. order_id COLUMN
    -- ============================================================================
    -- Check for NULL values (Result: 0 NULLs found)
    SELECT
        COUNT(*)
    FROM bronze.order_items
    WHERE order_id IS NULL;

    -- Check for leading or trailing spaces (Result: None found)
    SELECT
        order_id
    FROM bronze.order_items
    WHERE order_id LIKE ' %'
    OR order_id LIKE '% ';

    -- Check for duplicate order_id values (Expected: an order can contain multiple items)
    SELECT
        order_id
    FROM bronze.order_items
    GROUP BY order_id
    HAVING COUNT(order_id) > 1;


    -- ============================================================================
    -- 2. order_item_id COLUMN
    -- ============================================================================
    -- Check for NULL values (Result: 0 NULLs found)
    SELECT
        order_item_id
    FROM bronze.order_items
    WHERE order_item_id IS NULL;

    -- Count distinct item numbers
    SELECT
        COUNT(DISTINCT order_item_id)::INTEGER
    FROM bronze.order_items
    ORDER BY order_item_id ASC;

    -- Top 10 orders with the most line items
    SELECT
        order_id,
        COUNT(*) AS total_items
    FROM bronze.order_items
    GROUP BY order_id
    ORDER BY total_items DESC
    LIMIT 10;

    -- Maximum item sequence number in a single order
    SELECT
        MAX(order_item_id::INTEGER)
    FROM bronze.order_items;

    -- High-level summary metrics
    SELECT
        COUNT(*)                        AS total_rows,
        COUNT(DISTINCT order_id)        AS total_orders,
        COUNT(DISTINCT product_id)      AS unique_products,
        MAX(order_item_id::INTEGER)     AS max_item_number
    FROM bronze.order_items;

    -- Frequency distribution of order_item_id
    SELECT
        order_item_id,
        COUNT(*) AS total_occurrences
    FROM bronze.order_items
    GROUP BY order_item_id
    ORDER BY order_item_id::INTEGER;

    -- Count of multi-item orders (unaliased subquery)
    SELECT
        COUNT(*)
    FROM (
        SELECT
            order_id
        FROM bronze.order_items
        GROUP BY order_id
        HAVING COUNT(*) > 1
    );

    -- Count of multi-item orders (aliased subquery)
    SELECT
        COUNT(*)
    FROM (
        SELECT
            order_id
        FROM bronze.order_items
        GROUP BY order_id
        HAVING COUNT(*) > 1
    ) AS multiple_orders;

    -- Count of single-item orders
    SELECT
        COUNT(*)
    FROM (
        SELECT
            order_id
        FROM bronze.order_items
        GROUP BY order_id
        HAVING COUNT(*) = 1
    ) AS single_orders;

    -- Verify sequential numbering (starts at 1, no gaps per order)
    SELECT
        order_id,
        COUNT(*)                    AS item_count,
        MIN(order_item_id::INTEGER) AS min_item_no,
        MAX(order_item_id::INTEGER) AS max_item_no
    FROM bronze.order_items
    GROUP BY order_id
    HAVING MIN(order_item_id::INTEGER) <> 1
        OR MAX(order_item_id::INTEGER) <> COUNT(*);


    -- ============================================================================
    -- 3. product_id COLUMN
    -- ============================================================================
    SELECT
        product_id
    FROM bronze.order_items;

    -- Check for NULL values (Result: None found)
    SELECT
        product_id
    FROM bronze.order_items
    WHERE product_id IS NULL;

    -- Check for leading or trailing spaces (Result: None found)
    SELECT
        product_id
    FROM bronze.order_items
    WHERE TRIM(product_id) <> product_id;

    -- Check products appearing in multiple order rows
    SELECT
        product_id,
        COUNT(*)
    FROM bronze.order_items
    GROUP BY product_id
    HAVING COUNT(product_id) > 1;


    -- ============================================================================
    -- 4. seller_id COLUMN
    -- ============================================================================
    -- Check for NULL values (Result: None found)
    SELECT
        seller_id
    FROM bronze.order_items
    WHERE seller_id IS NULL;


    -- ============================================================================
    -- 5. shipping_limit_date COLUMN
    -- ============================================================================
    SELECT
        shipping_limit_date
    FROM bronze.order_items;

    -- Earliest and latest shipping limit dates (Result: "2016-09-19 00:15:34" to "2020-04-09 22:35:08")
    SELECT
        MIN(shipping_limit_date)::TIMESTAMP AS earliest_date,
        MAX(shipping_limit_date)::TIMESTAMP AS latest_date
    FROM bronze.order_items;

    -- Validate timestamp format and filter dates after 2018-10-17
    SELECT
        shipping_limit_date
    FROM bronze.order_items
    WHERE pg_input_is_valid(TRIM(shipping_limit_date), 'timestamp')
    AND shipping_limit_date > '2018-10-17';

    -- Inspect post-2018 shipping deadlines against order lifecycle timestamps
    SELECT
        oi.order_id,
        oi.shipping_limit_date,
        o.order_purchase_timestamp,
        o.order_approved_at,
        o.order_delivered_carrier_date,
        o.order_delivered_customer_date,
        o.order_status
    FROM bronze.order_items oi
    JOIN bronze.orders o
        ON oi.order_id = o.order_id
    WHERE oi.shipping_limit_date::TIMESTAMP > TIMESTAMP '2018-12-31'
    ORDER BY oi.shipping_limit_date DESC;

    -- Compare post-2018 shipping_limit_date against other order timestamps
    SELECT
        oi.order_id,
        oi.shipping_limit_date,
        CASE
            WHEN oi.shipping_limit_date = o.order_purchase_timestamp      THEN 'Matches purchase date'
            WHEN oi.shipping_limit_date = o.order_approved_at           THEN 'Matches approval date'
            WHEN oi.shipping_limit_date = o.order_delivered_carrier_date  THEN 'Matches carrier date'
            WHEN oi.shipping_limit_date = o.order_delivered_customer_date THEN 'Matches customer delivery date'
            ELSE 'No matching timestamp'
        END AS date_comparison
    FROM bronze.order_items oi
    JOIN bronze.orders o
        ON oi.order_id = o.order_id
    WHERE oi.shipping_limit_date > '2018-12-31';

    -- Check if post-2018 shipping deadlines occur after all other order events
    SELECT
        oi.order_id,
        oi.shipping_limit_date,
        o.order_purchase_timestamp,
        o.order_approved_at,
        o.order_delivered_carrier_date,
        o.order_delivered_customer_date
    FROM bronze.order_items oi
    JOIN bronze.orders o
        ON oi.order_id = o.order_id
    WHERE oi.shipping_limit_date > '2018-12-31'
    AND o.order_purchase_timestamp < oi.shipping_limit_date
    AND (o.order_approved_at IS NULL           OR o.order_approved_at < oi.shipping_limit_date)
    AND (o.order_delivered_carrier_date IS NULL OR o.order_delivered_carrier_date < oi.shipping_limit_date)
    AND (o.order_delivered_customer_date IS NULL OR o.order_delivered_customer_date < oi.shipping_limit_date);

    -- Calculate difference between shipping deadline and actual carrier handover date	
    SELECT
        oi.order_id,
        oi.shipping_limit_date,
        o.order_delivered_carrier_date,
        oi.shipping_limit_date::TIMESTAMP - o.order_delivered_carrier_date::TIMESTAMP AS date_difference
    FROM bronze.order_items oi
    JOIN bronze.orders o
        ON oi.order_id = o.order_id
    WHERE oi.shipping_limit_date > '2018-12-31';

    -- Count rows after Oct 2018 and Dec 2018 (Result: 112650 total | 4 after 2018 | 4 after Oct 2018)
    SELECT
        COUNT(*)                                                                AS total_rows,
        COUNT(*) FILTER (WHERE shipping_limit_date::TIMESTAMP > TIMESTAMP '2018-12-31') AS after_2018,
        COUNT(*) FILTER (WHERE shipping_limit_date::TIMESTAMP > TIMESTAMP '2018-10-17') AS after_oct_2018
    FROM bronze.order_items;

    -- Distribution of days between purchase and shipping deadline
    SELECT
        EXTRACT(DAY FROM (oi.shipping_limit_date::TIMESTAMP - o.order_purchase_timestamp::TIMESTAMP)) AS days_gap,
        COUNT(*) AS n
    FROM bronze.order_items oi
    JOIN bronze.orders o
        ON oi.order_id = o.order_id
    GROUP BY 1
    ORDER BY 1 DESC
    LIMIT 20;

    -- Check if shipping deadline ever precedes purchase timestamp (Result: 0)
    SELECT
        COUNT(*)
    FROM bronze.order_items oi
    JOIN bronze.orders o
        ON oi.order_id = o.order_id
    WHERE oi.shipping_limit_date::TIMESTAMP < o.order_purchase_timestamp::TIMESTAMP;

    -- Inspect specific items with shipping_limit_date after 2018-12-31
    SELECT
        oi.order_id,
        oi.order_item_id,
        oi.product_id,
        oi.shipping_limit_date,
        o.order_purchase_timestamp
    FROM bronze.order_items oi
    JOIN bronze.orders o
        ON oi.order_id = o.order_id
    WHERE oi.shipping_limit_date::TIMESTAMP > TIMESTAMP '2018-12-31'
    ORDER BY oi.order_id, oi.order_item_id;


    -- ============================================================================
    -- 6. price COLUMN
    -- ============================================================================
    -- Check for NULL values or leading/trailing spaces
    SELECT
        price
    FROM bronze.order_items
    WHERE TRIM(price) <> price
    OR price IS NULL;

    -- Min, max, and average price
    SELECT
        MAX(price::NUMERIC)             AS max_price,
        MIN(price::NUMERIC)             AS min_price,
        ROUND(AVG(price::NUMERIC), 3)   AS avg_price
    FROM bronze.order_items;

    -- Check for negative prices
    SELECT
        price::NUMERIC
    FROM bronze.order_items
    WHERE price::NUMERIC < 0;

    -- Check for empty strings
    SELECT
        COUNT(*)
    FROM bronze.order_items
    WHERE TRIM(price) = '';

    -- Validate numeric castability
    SELECT
        price
    FROM bronze.order_items
    WHERE price IS NOT NULL
    AND NOT pg_input_is_valid(TRIM(price), 'numeric');

    -- Check for zero prices (cast value)
    SELECT
        price::NUMERIC
    FROM bronze.order_items
    WHERE price::NUMERIC = 0;

    -- Check for values with more than 2 decimal places
    SELECT
        price
    FROM bronze.order_items
    WHERE price::NUMERIC <> ROUND(price::NUMERIC, 2);

    -- Check for zero prices (full row)
    SELECT *
    FROM bronze.order_items
    WHERE price::NUMERIC = 0;

    -- Check composite primary key uniqueness: (order_id, order_item_id)
    SELECT
        order_id,
        order_item_id,
        COUNT(*)
    FROM bronze.order_items
    GROUP BY order_id, order_item_id
    HAVING COUNT(*) > 1;


    -- ============================================================================
    -- 7. freight_value COLUMN (Basic Quality Checks)
    -- ============================================================================
    SELECT
        freight_value
    FROM bronze.order_items;

    -- Check for NULLs or leading/trailing spaces (Result: None found)
    SELECT
        freight_value
    FROM bronze.order_items
    WHERE TRIM(freight_value) <> freight_value
    OR freight_value IS NULL;

    -- Min, max, and average freight value (Result: max 409.68 | min 0.00 | avg 19.990)
    SELECT
        MAX(freight_value::NUMERIC)             AS max_price,
        MIN(freight_value::NUMERIC)             AS min_price,
        ROUND(AVG(freight_value::NUMERIC), 3)   AS avg_price
    FROM bronze.order_items;

    -- Check for empty strings (Result: 0)
    SELECT
        COUNT(*)
    FROM bronze.order_items
    WHERE TRIM(freight_value) = '';

    -- Validate numeric castability
    SELECT
        freight_value
    FROM bronze.order_items
    WHERE freight_value IS NOT NULL
    AND NOT pg_input_is_valid(TRIM(freight_value), 'numeric');

    -- Check for zero freight values (cast value)
    SELECT
        freight_value::NUMERIC
    FROM bronze.order_items
    WHERE freight_value::NUMERIC = 0;

    -- Check for values with more than 2 decimal places
    SELECT
        freight_value
    FROM bronze.order_items
    WHERE freight_value::NUMERIC <> ROUND(freight_value::NUMERIC, 2);

    -- Check for zero freight values (full row)
    SELECT *
    FROM bronze.order_items
    WHERE freight_value::NUMERIC = 0;

    -- Check composite primary key uniqueness: (order_id, order_item_id)
    SELECT
        order_id,
        order_item_id,
        COUNT(*)
    FROM bronze.order_items
    GROUP BY order_id, order_item_id
    HAVING COUNT(*) > 1;


    -- ============================================================================
    -- 8. freight_value COLUMN (Deep-Dive Investigation of Zero-Freight Rows)
    -- ============================================================================
    -- Inspect rows with zero freight (Result: 383 rows)
    SELECT *
    FROM bronze.order_items
    WHERE freight_value::NUMERIC = 0;

    SELECT
        freight_value::NUMERIC
    FROM bronze.order_items
    WHERE freight_value::NUMERIC = 0;

    -- Summary counts for zero-freight rows (Result: 383 rows | 339 orders | 10 products | 9 sellers)
    SELECT
        COUNT(*)                    AS total_zero_freight_rows,
        COUNT(DISTINCT order_id)    AS distinct_orders,
        COUNT(DISTINCT product_id)  AS distinct_products,
        COUNT(DISTINCT seller_id)   AS distinct_sellers
    FROM bronze.order_items
    WHERE freight_value::NUMERIC = 0;

    -- Check which products have zero freight
    SELECT
        product_id,
        COUNT(*) AS zero_freight_count
    FROM bronze.order_items
    WHERE freight_value::NUMERIC = 0
    GROUP BY product_id;

    -- Verify total sum of zero-freight rows grouped by seller
    SELECT
        SUM(zero_freight_count) AS sum_count
    FROM (
        SELECT
            seller_id,
            COUNT(*) AS zero_freight_count
        FROM bronze.order_items
        WHERE freight_value::NUMERIC = 0
        GROUP BY seller_id
        ORDER BY zero_freight_count DESC
    ) AS t;

    -- Check order statuses for zero-freight items (Result: "delivered": 381 | "shipped": 2)
    SELECT
        o.order_status,
        COUNT(*) AS total_freight_zero_in_order_status
    FROM bronze.order_items AS oi
    JOIN bronze.orders AS o
        ON oi.order_id = o.order_id
    WHERE oi.freight_value::NUMERIC = 0
    GROUP BY o.order_status;

    -- Check item price breakdown on zero-freight rows
    SELECT
        COUNT(*)                                        AS total_zero_freight_rows,
        COUNT(*) FILTER (WHERE price::NUMERIC > 0)      AS positive_product_price,
        COUNT(*) FILTER (WHERE price::NUMERIC = 0)      AS zero_product_price
    FROM bronze.order_items
    WHERE freight_value::NUMERIC = 0;

    -- Top 10 sellers with zero-freight rows
    SELECT
        oi.seller_id,
        COUNT(*) AS zero_freight_rows
    FROM bronze.order_items oi
    WHERE oi.freight_value::NUMERIC = 0
    GROUP BY oi.seller_id
    ORDER BY zero_freight_rows DESC
    LIMIT 10;

    -- Zero-freight percentage for top 4 sellers
    SELECT
        seller_id,
        COUNT(*)                                                                AS total_rows,
        COUNT(*) FILTER (WHERE freight_value::NUMERIC = 0)                      AS zero_freight_rows,
        ROUND(100.0 * COUNT(*) FILTER (WHERE freight_value::NUMERIC = 0) / COUNT(*), 1) AS pct_zero
    FROM bronze.order_items
    WHERE seller_id IN (
        '7d13fca15225358621be4086e1eb0964',
        '955fee9216a65b617aa5c0531780ce60',
        '4869f7a5dfa277a7dca6462dcf3b52b2',
        '1f50f920176fa81dab994f9023523100'
    )
    GROUP BY seller_id;

    -- Product-level breakdown for top zero-freight seller
    SELECT
        product_id,
        COUNT(*)                                            AS rows_total,
        COUNT(*) FILTER (WHERE freight_value::NUMERIC = 0)  AS zero_freight_rows
    FROM bronze.order_items
    WHERE seller_id = '7d13fca15225358621be4086e1eb0964'
    GROUP BY product_id
    ORDER BY zero_freight_rows DESC
    LIMIT 10;

    -- Monthly trend of zero-freight rows for product '53b36df67ebb7c41585e8d54d6772e08'
    SELECT
        DATE_TRUNC('month', shipping_limit_date::TIMESTAMP) AS month,
        COUNT(*)                                            AS rows_total,
        COUNT(*) FILTER (WHERE freight_value::NUMERIC = 0)  AS zero_freight_rows
    FROM bronze.order_items
    WHERE product_id = '53b36df67ebb7c41585e8d54d6772e08'
    GROUP BY 1
    ORDER BY 1;





    SELECT 
        count(*)
    FROM bronze.order_items
    WHERE NOT  pg_input_is_valid(TRIM(shipping_limit_date) ,'TIMESTAMP') 

    -- NO of row returned is zero

    -- Price median, 99th percentile and top-10 prices, to review the 6,735.00 maximum.


    -- Find the median price
    SELECT
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price::NUMERIC) AS median_price
    FROM bronze.order_items;
    -- the median price is 74.99

    SELECT
        PERCENTILE_CONT(0.99) WITHIN GROUP (ORDER BY price::NUMERIC) AS  th_percentile
    FROM bronze.order_items;
    -- 890

    SELECT
        order_id, order_item_id, product_id, seller_id, price
    FROM bronze.order_items
    ORDER BY price ::FLOAT DESC
    LIMIT 10;



    SELECT COUNT(*)
    FROM bronze.order_items oi
    LEFT JOIN bronze.orders o ON o.order_id = oi.order_id
    WHERE o.order_id IS NULL;

    SELECT COUNT(*)
    FROM bronze.order_items oi
    LEFT JOIN bronze.products p ON p.product_id = oi.product_id
    WHERE p.product_id IS NULL;

    SELECT COUNT(*)
    FROM bronze.order_items oi
    LEFT JOIN bronze.sellers s ON s.seller_id = oi.seller_id
    WHERE s.seller_id IS NULL;


    SELECT order_id, order_item_id, product_id, seller_id, shipping_limit_date
    FROM bronze.order_items
    WHERE order_id = 'c2bb89b5c1dd978d507284be78a04cb2';


    SELECT
        DATE_TRUNC('month', shipping_limit_date::TIMESTAMP) AS month,
        COUNT(*) AS rows_total,
        COUNT(*) FILTER (WHERE freight_value::NUMERIC = 0) AS zero_freight_rows
    FROM bronze.order_items
    WHERE product_id = '53b36df67ebb7c41585e8d54d6772e08'
    AND seller_id  = '7d13fca15225358621be4086e1eb0964'
    GROUP BY 1
    ORDER BY 1;

    SELECT COUNT(*) FROM bronze.order_items WHERE shipping_limit_date IS NULL;