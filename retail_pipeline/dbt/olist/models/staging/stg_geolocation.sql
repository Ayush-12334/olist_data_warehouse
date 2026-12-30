{{ config(materialized='table') }}

select
    trim(geolocation_zip_code_prefix)::char(5) as geolocation_zip_code_prefix,
    trim(geolocation_lat)::numeric as geolocation_lat,
    trim(geolocation_lng)::numeric as geolocation_lng,
    regexp_replace(lower(unaccent(trim(geolocation_city))), '\s+', ' ', 'g') as geolocation_city,
    upper(trim(geolocation_state))::char(2) as geolocation_state,
    (trim(geolocation_lat)::numeric not between -34 and 5.5
        or trim(geolocation_lng)::numeric not between -74 and -28.5)::int as is_outside_brazil,
    (trim(geolocation_city) !~ '^[[:alpha:] .''-]+$')::int as is_city_suspicious
from {{ source('bronze', 'geolocation') }}
