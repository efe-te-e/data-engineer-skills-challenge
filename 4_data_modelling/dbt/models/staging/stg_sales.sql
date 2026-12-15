-- A redelivered transaction_id is a correction, not a duplicate: RAW
-- accumulates (nothing is ever deleted from it), so _occurrence orders the
-- newest delivery of a given key first and keeps only that one. An older
-- delivery of the same key is quarantined as a duplicate rather than fed
-- into the merge, so fact_sales always reflects the latest version.

with source as (
    select
        *,
        row_number() over (
            partition by transaction_id
            order by _loaded_at desc
        ) as _occurrence
    from {{ source('raw', 'raw_sales') }}
),

validated as (
    select
        try_to_number(s.transaction_id)  as transaction_id,
        try_to_date(s.date)               as date_key,
        try_to_number(s.customer_id)      as customer_id,
        try_to_number(s.product_id)       as product_id,
        try_to_number(s.amount)           as amount,
        s._filename, s._row_number, s._loaded_at, s._occurrence,
        case
            when s._occurrence > 1                          then 'duplicate_delivery'
            when try_to_number(s.transaction_id) is null     then 'invalid_transaction_id'
            when try_to_date(s.date) is null                 then 'invalid_date'
            when try_to_number(s.customer_id) is null        then 'invalid_customer_id'
            when try_to_number(s.product_id) is null         then 'invalid_product_id'
            when try_to_number(s.amount) is null
                 or try_to_number(s.amount) <= 0              then 'invalid_amount'
            else null
        end as reject_reason
    from source s
)

select * from validated
