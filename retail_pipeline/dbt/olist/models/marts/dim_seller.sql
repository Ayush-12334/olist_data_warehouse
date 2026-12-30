select
    s.*,
    g.lat,
    g.lng
from {{ ref('stg_sellers') }} s
left join {{ ref('stg_geolocation_zip') }} g
    on g.zip_code_prefix = s.seller_zip_code_prefix