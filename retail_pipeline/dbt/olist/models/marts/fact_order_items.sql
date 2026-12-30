SELECT 
    i.order_id,
    i.order_item_id,
    i.product_id,
    i.seller_id,
    c.customer_unique_id,
    o.order_purchase_timestamp::date as purchase_date,
    o.order_status,
    pay.payment_type,
    i.price,
    i.freight_value,
    o.order_delivered_customer_date::date
        - o.order_purchase_timestamp::date as delivery_days,
    o.order_delivered_customer_date::date
        - o.order_estimated_delivery_date::date as delay_days,
    o.order_delivered_customer_date::date
        > o.order_estimated_delivery_date::date as is_late,
    rev.review_score,
    i.is_shipping_date_suspicious,
    i.is_free_shipping
    

FROM {{ ref('stg_order_items')}} i
JOIN {{ ref('stg_orders')}} o using (order_id)
JOIN {{ ref('stg_customers')}} c using (customer_id)
LEFT JOIN {{ ref('int_order_payment')}} pay using (order_id)
LEFT JOIN {{ ref('int_order_review')}} rev using (order_id)


