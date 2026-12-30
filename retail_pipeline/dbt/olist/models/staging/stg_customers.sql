select * from {{ source('silver', 'silver_customers') }}
