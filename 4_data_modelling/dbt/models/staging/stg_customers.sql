-- Validation + the country -> ISO-3 transform. Nothing is dropped here --
-- a row that fails gets a reject_reason and is excluded downstream by
-- dim_customers, but still visible to data_quality_rejects.

with source as (
    select * from {{ source('raw', 'raw_customers') }}
),

validated as (
    select
        try_to_number(s.customer_id)          as customer_id,
        nullif(trim(s.name), '')               as name,
        lower(trim(s.email))                   as email,
        trim(s.country)                        as country_raw,
        {{ target.database }}.analytics.iso_alpha3(trim(s.country)) as country,
        s._filename, s._row_number, s._loaded_at,
        case
            when try_to_number(s.customer_id) is null          then 'invalid_customer_id'
            when nullif(trim(s.name), '') is null                then 'missing_name'
            when s.country is not null
                 and {{ target.database }}.analytics.iso_alpha3(trim(s.country)) is null
                 then 'unmapped_country'
            else null
        end as reject_reason
    from source s
)

select * from validated
