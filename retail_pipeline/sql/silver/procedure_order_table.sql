CREATE SCHEMA IF NOT EXISTS silver;

CREATE TABLE IF NOT EXISTS silver.silver_orders (
    order_id TEXT,
    customer_id TEXT,
    order_status TEXT,
    order_purchase_timestamp TIMESTAMP,
    order_approved_at TIMESTAMP,
    order_delivered_carrier_date TIMESTAMP,
    order_delivered_customer_date TIMESTAMP,
    order_estimated_delivery_date TIMESTAMP,

    is_approval_missing_for_delivered INTEGER,
    is_carrier_date_missing INTEGER,
    is_customer_date_missing INTEGER,
    is_carrier_before_approval INTEGER,
    is_delivered_before_carrier INTEGER
);

CREATE OR REPLACE PROCEDURE silver.load_orders()
LANGUAGE plpgsql
AS $$

BEGIN
	TRUNCATE TABLE silver.silver_orders;


    INSERT INTO silver.silver_orders (
        order_id,
        customer_id,
        order_status,
        order_purchase_timestamp,
        order_approved_at,
        order_delivered_carrier_date,
        order_delivered_customer_date,
        order_estimated_delivery_date,
        is_approval_missing_for_delivered,
        is_carrier_date_missing,
        is_customer_date_missing,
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
	*,
	 CASE
	 	WHEN order_status ='delivered' AND order_approved_at IS NULL
	 	THEN 1 ELSE 0 END AS is_approval_missing_for_delivered,
	 CASE
	   WHEN order_status IN ('delivered') AND order_delivered_carrier_date IS NULL
	   THEN 1 ELSE 0 END AS is_carrier_date_missing,

	 CASE
	 	WHEN order_status IN('delivered') AND order_delivered_customer_date  IS NULL
		THEN 1 ELSE 0 END AS is_customer_date_missing,

	 CASE 
	 	WHEN order_delivered_carrier_date < order_approved_at
      	THEN 1 ELSE 0 END AS is_carrier_before_approval,

	 CASE 
		WHEN order_delivered_customer_date < order_delivered_carrier_date
      	THEN 1 ELSE 0 END AS is_delivered_before_carrier
FROM cleaned;

	RAISE NOTICE 'Silver_Orders_Loaded_Successfully';

EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Error occurred: %', SQLERRM;
		RAISE;
		


END;
$$;

