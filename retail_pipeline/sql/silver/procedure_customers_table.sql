CREATE SCHEMA IF NOT EXISTS silver;


CREATE TABLE IF NOT EXISTS silver.silver_customers(
	customer_id						TEXT PRIMARY KEY,
	customer_unique_id 				TEXT NOT NULL,
	customer_zip_code_prefix		CHAR(5),
	customer_city 					TEXT,
	customer_state					CHAR(2)
);

--========================================
----------LOAD PROCEDURE -----------------
--========================================

CREATE OR REPLACE PROCEDURE  silver.load_customer()
LANGUAGE plpgsql
AS
$$
DECLARE
	v_bronze BIGINT;
	v_silver BIGINT;
BEGIN
	TRUNCATE TABLE silver.silver_customers;
	INSERT INTO silver.silver_customers(
		customer_id,
		customer_unique_id,
		customer_zip_code_prefix,
		customer_city,
		customer_state
	)
	SELECT
		TRIM(customer_id)									AS customer_id,
		TRIM(customer_unique_id)							AS customer_unique_id,
		TRIM(customer_zip_code_prefix)						AS customer_zip_code_prefix,

		LOWER(TRIM(customer_city))      					AS customer_city,
		UPPER(TRIM(customer_state)) 						AS customer_state
	FROM bronze.customers;
	
	SELECT COUNT(*) INTO v_bronze FROM bronze.customers;
	SELECT COUNT(*) INTO v_silver FROM silver.silver_customers;

	IF v_bronze <> v_silver THEN  
		RAISE EXCEPTION 'row count mismatch : bronze=% ,silver=%', v_bronze,v_silver;

	END If;
		RAISE NOTICE 'silver.silver_customer loaded : % rows',v_silver;
	END;
$$;

--============================================================
-- 2. VALIDATION PROCEDURE
-- Expected values come from the bronze.customers profiling report.
-- They fit the current Olist extract only.
-- ============================================================

CREATE OR REPLACE PROCEDURE silver.validate_customer()
LANGUAGE plpgsql	
AS
	$$	

	DECLARE
		 r 			RECORD;
		 v_bronze 	BIGINT;
		 v_failures 	INTEGER:=0;
	BEGIN
		SELECT COUNT(*) INTO v_bronze FROM bronze.customers;


	FOR r IN

		WITH s AS (

			SELECT
				COUNT(*)                   		 			AS total_rows,
				COUNT(DISTINCT(customer_id))	 			AS distinct_ids,
				COUNT(DISTINCT(customer_unique_id))			AS distinct_people,
				COUNT(DISTINCT(customer_zip_code_prefix))	AS distinct_zips,
				COUNT(DISTINCT(customer_city)) 				AS distinct_cities,
				COUNT(DISTINCT(customer_state)) 			AS distinct_states,
				COUNT(*) FILTER (WHERE customer_id IS NULL
									OR customer_unique_id IS NULL
									OR customer_zip_code_prefix IS NULL
									OR customer_city IS NULL	
									OR customer_state IS NULL
									) AS null_values, 
				COUNT(*) FILTER (WHERE customer_zip_code_prefix !~ '^[0-9]{5}$')  AS bad_zip,
				COUNT(*) FILTER (WHERE customer_state !~'^[A-Z]{2}$')             AS bad_state,
				COUNT(*) FILTER  (WHERE customer_city<> LOWER(customer_city)) 	  AS city_not_lower

		FROM silver.silver_customers
		),
		orphan AS (
				SELECT 
				COUNT(*) as orphan_orders
				FROM silver.silver_orders o
				LEFT JOIN silver.silver_customers c
				ON o.customer_id = c.customer_id
				WHERE c.customer_id IS NULL
				
			
		)

	SELECT c.check_name, c.actual, c.expected
	FROM s
	CROSS JOIN orphan
	CROSS JOIN LATERAL (
	    VALUES
	    ('row count equals bronze',        s.total_rows::NUMERIC,         v_bronze::NUMERIC),
	    ('total rows',                     s.total_rows::NUMERIC,         99441::NUMERIC),
	    ('distinct customer_id',           s.distinct_ids::NUMERIC,       99441::NUMERIC),
	    ('distinct customer_unique_id',    s.distinct_people::NUMERIC,    96096::NUMERIC),
	    ('distinct zip prefixes',          s.distinct_zips::NUMERIC,      14994::NUMERIC),
	    ('distinct cities',                s.distinct_cities::NUMERIC,    4119::NUMERIC),
	    ('distinct states',                s.distinct_states::NUMERIC,    27::NUMERIC),
	    ('NULL values',                    s.null_values::NUMERIC,        0::NUMERIC),
	    ('zip not 5 digits',               s.bad_zip::NUMERIC,            0::NUMERIC),
	    ('state not 2 uppercase letters',  s.bad_state::NUMERIC,          0::NUMERIC),
	    ('city not lowercase',             s.city_not_lower::NUMERIC,     0::NUMERIC),
	    ('silver orders without customer', orphan.orphan_orders::NUMERIC, 0::NUMERIC)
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
        RAISE EXCEPTION 'silver_customers validation failed: % check(s)', v_failures;
    END IF;

    RAISE NOTICE 'silver_customers validation passed';
END;
$$;

		