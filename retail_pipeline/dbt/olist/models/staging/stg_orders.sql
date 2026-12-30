with c as (
    select
        trim(order_id) as order_id,
        trim(customer_id) as customer_id,
        lower(trim(order_status)) as order_status,
        nullif(trim(order_purchase_timestamp), '')::timestamp as order_purchase_timestamp,
        nullif(trim(order_approved_at), '')::timestamp as order_approved_at,
        nullif(trim(order_delivered_carrier_date), '')::timestamp as order_delivered_carrier_date,
        nullif(trim(order_delivered_customer_date), '')::timestamp as order_delivered_customer_date,
        nullif(trim(order_estimated_delivery_date), '')::timestamp as order_estimated_delivery_date
    from {{ source('bronze', 'orders') }}
)
select c.*,
    (order_status = 'delivered' and order_approved_at is null)::int as is_approval_missing_for_delivered,
    (order_status = 'delivered' and order_delivered_carrier_date is null)::int as is_carrier_date_missing,
    (order_status = 'delivered' and order_delivered_customer_date is null)::int as is_customer_date_missing,
    coalesce((order_delivered_carrier_date < order_purchase_timestamp)::int, 0) as is_carrier_before_purchase,
    coalesce((order_delivered_carrier_date < order_approved_at)::int, 0) as is_carrier_before_approval,
    coalesce((order_delivered_customer_date < order_delivered_carrier_date)::int, 0) as is_delivered_before_carrier
from c
