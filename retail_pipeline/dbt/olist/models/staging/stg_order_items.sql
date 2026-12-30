with c as (
    select
        trim(order_id) as order_id,
        trim(order_item_id)::int as order_item_id,
        trim(product_id) as product_id,
        trim(seller_id) as seller_id,
        nullif(trim(shipping_limit_date), '')::timestamp as shipping_limit_date,
        trim(price)::numeric(10,2) as price,
        trim(freight_value)::numeric(10,2) as freight_value
    from {{ source('bronze', 'order_items') }}
)
select c.*,
    coalesce((c.shipping_limit_date > o.order_purchase_timestamp + interval '365 days')::int, 0) as is_shipping_date_suspicious,
    (c.freight_value = 0)::int as is_free_shipping
from c
left join {{ ref('stg_orders') }} o using (order_id)
