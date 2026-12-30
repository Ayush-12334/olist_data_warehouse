with c as (
    select
        trim(review_id) as review_id,
        trim(order_id) as order_id,
        trim(review_score)::int as review_score,
        case when review_comment_title ~ '\S'
             then btrim(review_comment_title, E' \t\r\n') end as review_comment_title,
        case when review_comment_message ~ '\S'
             then btrim(review_comment_message, E' \t\r\n') end as review_comment_message,
        trim(review_creation_date)::timestamp as review_creation_date,
        trim(review_answer_timestamp)::timestamp as review_answer_timestamp
    from {{ source('bronze', 'order_reviews') }}
),
shared as (
    select review_id from c
    group by review_id
    having count(distinct order_id) > 1
)
select c.*,
    (s.review_id is not null)::int as is_review_shared_across_orders,
    coalesce((c.review_creation_date < o.order_purchase_timestamp)::int, 0) as is_review_before_purchase
from c
left join shared s using (review_id)
left join {{ ref('stg_orders') }} o using (order_id)


