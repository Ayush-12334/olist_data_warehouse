with c as (
    select
        trim(order_id) as order_id,
        trim(payment_sequential)::int as payment_sequential,
        lower(trim(payment_type)) as payment_type,
        trim(payment_installments)::int as payment_installments,
        trim(payment_value)::numeric(10,2) as payment_value
    from {{ source('bronze', 'order_payments') }}
),
pay as (
    select order_id, sum(payment_value) as paid,
        (min(payment_sequential) <> 1 or max(payment_sequential) <> count(*))::int as is_sequence_gap
    from c group by order_id
),
items as (
    select order_id, sum(price + freight_value) as item_total
    from {{ ref('stg_order_items') }} group by order_id
)
select c.*,
    (c.payment_type = 'not_defined')::int as is_payment_type_undefined,
    (c.payment_value = 0)::int as is_zero_value,
    (c.payment_installments = 0)::int as is_zero_installments,
    p.is_sequence_gap,
    coalesce((abs(p.paid - i.item_total) > 0.01)::int, 0) as is_amount_mismatch
from c
join pay p using (order_id)
left join items i using (order_id)
