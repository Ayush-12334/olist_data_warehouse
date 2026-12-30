select
    trim(customer_id) as customer_id,
    trim(customer_unique_id) as customer_unique_id,
    trim(customer_zip_code_prefix)::char(5) as customer_zip_code_prefix,
    lower(trim(customer_city)) as customer_city,
    upper(trim(customer_state))::char(2) as customer_state
from {{ source('bronze', 'customers') }}
