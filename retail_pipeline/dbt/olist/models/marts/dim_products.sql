SELECT
    p.*,
    coalesce(t.product_category_name_english,
             p.product_category_name) AS category_english
FROM {{ ref('stg_products') }} p
LEFT JOIN  {{ ref('stg_category_translation') }} t
    ON t.product_category_name = p.product_category_name