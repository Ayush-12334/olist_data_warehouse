select order_id, order_item_id::text as line from {{ ref('stg_order_items') }} group by 1, 2 having count(*) > 1
union all
select order_id, payment_sequential::text from {{ ref('stg_order_payments') }} group by 1, 2 having count(*) > 1
union all
select order_id, review_id from {{ ref('stg_order_reviews') }} group by 1, 2 having count(*) > 1
