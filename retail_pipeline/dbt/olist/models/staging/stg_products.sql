with c as (
    select
        trim(product_id) as product_id,
        nullif(trim(product_category_name), '') as product_category_name,
        nullif(trim(product_name_lenght), '')::int as product_name_length,
        nullif(trim(product_description_lenght), '')::int as product_description_length,
        nullif(trim(product_photos_qty), '')::int as product_photos_qty,
        nullif(trim(product_weight_g), '')::int as product_weight_g,
        nullif(trim(product_length_cm), '')::int as product_length_cm,
        nullif(trim(product_height_cm), '')::int as product_height_cm,
        nullif(trim(product_width_cm), '')::int as product_width_cm
    from {{ source('bronze', 'products') }}
)
select c.*,
    (c.product_category_name is null or c.product_name_length is null
        or c.product_description_length is null or c.product_photos_qty is null)::int as is_catalog_info_missing,
    coalesce((c.product_weight_g = 0)::int, 0) as is_weight_zero,
    (c.product_weight_g is null or c.product_length_cm is null
        or c.product_height_cm is null or c.product_width_cm is null)::int as is_dimensions_missing,
    (c.product_category_name is not null and t.product_category_name is null)::int as is_category_untranslated
from c
left join {{ ref('stg_category_translation') }} t using (product_category_name)
