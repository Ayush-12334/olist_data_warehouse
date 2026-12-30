SELECT
    DISTINCT ON (order_id)
    order_id,
    payment_type
FROM {{ref('stg_order_payments')}}
ORDER BY
    order_id,
    payment_value DESC,
    payment_sequential