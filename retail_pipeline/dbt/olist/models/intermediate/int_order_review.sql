SELECT DISTINCT ON (order_id)
    order_id,
    review_score
FROM {{ ref('stg_order_reviews') }}
ORDER BY
    order_id,
    review_answer_timestamp DESC,
    review_id
