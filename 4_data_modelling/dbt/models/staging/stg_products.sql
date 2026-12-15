with source as (
    select * from {{ source('raw', 'raw_products') }}
),

validated as (
    select
        try_to_number(s.product_id)           as product_id,
        nullif(trim(s.product_name), '')       as product_name,
        nullif(trim(s.category), '')           as category,
        try_to_number(s.price)                 as price,
        s._filename, s._row_number, s._loaded_at,
        case
            when try_to_number(s.product_id) is null     then 'invalid_product_id'
            when nullif(trim(s.product_name), '') is null then 'missing_product_name'
            when try_to_number(s.price) is null           then 'invalid_price'
            when try_to_number(s.price) < 0               then 'negative_price'
            else null
        end as reject_reason
    from source s
)

select * from validated
