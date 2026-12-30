{{ config(materialized='table') }}

select
    geolocation_zip_code_prefix as zip_code_prefix,
    (percentile_cont(0.5) within group (order by geolocation_lat))::numeric as lat,
    (percentile_cont(0.5) within group (order by geolocation_lng))::numeric as lng,
    mode() within group (order by geolocation_city) as city,
    mode() within group (order by geolocation_state) as state
from {{ ref('stg_geolocation') }}
where is_outside_brazil = 0
group by geolocation_zip_code_prefix
