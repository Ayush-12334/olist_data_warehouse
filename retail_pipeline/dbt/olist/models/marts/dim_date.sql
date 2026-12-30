SELECT
    d                           :: date AS date,
    EXTRACT(DAY FROM d)         :: int AS day,
    EXTRACT(MONTH FROM d)       :: int AS month,
    EXTRACT(YEAR FROM d)        :: int AS year,
    EXTRACT(isodow FROM d)     in (6,7) as is_weekend    

FROM generate_series(
    (SELECT MIN(order_purchase_timestamp)FROM {{ ref('stg_orders')}}),   -- start 
    (SELECT MAX(order_purchase_timestamp)FROM {{ref('stg_orders')}}),    -- stop 
    INTERVAL '1 day'                                                     -- step
) AS d