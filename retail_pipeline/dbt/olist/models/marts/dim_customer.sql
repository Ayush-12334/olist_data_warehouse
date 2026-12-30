with ranked as (
    select
        c.customer_unique_id,
        c.customer_zip_code_prefix,
        c.customer_city,
        c.customer_state,
        min(o.order_purchase_timestamp) over (
            partition by c.customer_unique_id) as first_order_at,
        row_number() over (
            partition by c.customer_unique_id
            order by o.order_purchase_timestamp desc, o.order_id) as rn
    from {{ ref('stg_customers') }} c
    join {{ ref('stg_orders') }} o using (customer_id)
)

select
    r.customer_unique_id,
    r.customer_city,
    r.customer_state,
    r.first_order_at,
    g.lat,
    g.lng
from ranked r
left join {{ ref('stg_geolocation_zip') }} g
    on g.zip_code_prefix = r.customer_zip_code_prefix
where r.rn = 1