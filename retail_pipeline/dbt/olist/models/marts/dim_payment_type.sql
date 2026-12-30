select
DISTINCT payment_type
FROM {{ref('stg_order_payments')}}
