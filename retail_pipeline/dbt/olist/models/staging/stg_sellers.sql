with c as (
    select
        trim(seller_id) as seller_id,
        trim(seller_zip_code_prefix)::char(5) as seller_zip_code_prefix,
        lower(unaccent(trim(seller_city))) as seller_city,
        upper(trim(seller_state))::char(2) as seller_state,
        (seller_city ~ '[/,\\()@0-9]'
          or position(chr(180) in seller_city) > 0
          or seller_city ~ '(^|[ /-])(ac|al|ap|am|ba|ce|df|es|go|ma|mt|ms|mg|pa|pb|pr|pe|pi|rj|rn|rs|ro|rr|sc|sp|se|to)$'
        )::int as is_city_suspicious
    from {{ source('bronze', 'sellers') }}
),
ref_state as (
    select trim(customer_zip_code_prefix)::char(5) as zip,
           min(upper(trim(customer_state))) as state
    from {{ source('bronze', 'customers') }}
    group by 1
)
select c.*,
    coalesce((c.seller_state <> r.state)::int, 0) as is_state_zip_mismatch
from c
left join ref_state r on r.zip = c.seller_zip_code_prefix
