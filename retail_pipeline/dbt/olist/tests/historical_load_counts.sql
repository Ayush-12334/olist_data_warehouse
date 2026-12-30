with checks as (
  select 'orders' as name, count(*) as actual, 99441 as expected from {{ ref('stg_orders') }}
  union all select 'customers', count(*), 99441 from {{ ref('stg_customers') }}
  union all select 'items', count(*), 112650 from {{ ref('stg_order_items') }}
  union all select 'payments', count(*), 103886 from {{ ref('stg_order_payments') }}
  union all select 'reviews', count(*), 99224 from {{ ref('stg_order_reviews') }}
  union all select 'products', count(*), 32951 from {{ ref('stg_products') }}
  union all select 'sellers', count(*), 3095 from {{ ref('stg_sellers') }}
  union all select 'translation', count(*), 71 from {{ ref('stg_category_translation') }}
  union all select 'geolocation', count(*), 1000163 from {{ ref('stg_geolocation') }}
  union all select 'zips', count(*), 19011 from {{ ref('stg_geolocation_zip') }}
  union all select 'carrier_before_approval', sum(is_carrier_before_approval), 1359 from {{ ref('stg_orders') }}
  union all select 'carrier_before_purchase', sum(is_carrier_before_purchase), 166 from {{ ref('stg_orders') }}
  union all select 'free_shipping', sum(is_free_shipping), 383 from {{ ref('stg_order_items') }}
  union all select 'suspicious_ship_date', sum(is_shipping_date_suspicious), 4 from {{ ref('stg_order_items') }}
  union all select 'zero_payment', sum(is_zero_value), 9 from {{ ref('stg_order_payments') }}
  union all select 'mismatch_orders', count(distinct order_id), 303 from {{ ref('stg_order_payments') }} where is_amount_mismatch = 1
  union all select 'shared_reviews', sum(is_review_shared_across_orders), 1603 from {{ ref('stg_order_reviews') }}
  union all select 'catalog_missing', sum(is_catalog_info_missing), 610 from {{ ref('stg_products') }}
  union all select 'suspicious_city', sum(is_city_suspicious), 36 from {{ ref('stg_sellers') }}
  union all select 'state_mismatch', sum(is_state_zip_mismatch), 35 from {{ ref('stg_sellers') }}
)
select * from checks where actual is distinct from expected
 