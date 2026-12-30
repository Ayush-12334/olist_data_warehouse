with c as (
  select 'orders' as check_name, count(*) as actual, 99441 as expected from {{ ref('stg_orders') }}
  union all select 'customers', count(*), 99441 from {{ ref('stg_customers') }}
  union all select 'order_items', count(*), 112650 from {{ ref('stg_order_items') }}
  union all select 'payments', count(*), 103886 from {{ ref('stg_order_payments') }}
  union all select 'reviews', count(*), 99224 from {{ ref('stg_order_reviews') }}
  union all select 'products', count(*), 32951 from {{ ref('stg_products') }}
  union all select 'sellers', count(*), 3095 from {{ ref('stg_sellers') }}
  union all select 'translation', count(*), 71 from {{ ref('stg_category_translation') }}
  union all select 'geolocation', count(*), 1000163 from {{ ref('stg_geolocation') }}
  union all select 'gold fact rows', count(*), 112650 from {{ ref('fact_order_items') }}
)
select case when actual = expected then 'PASS' else 'FAIL' end as result, *
from c
