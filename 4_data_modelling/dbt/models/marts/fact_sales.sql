-- Grain: one sales transaction line.
--
-- Inner joins on purpose: a sales row whose customer or product didn't
-- survive validation has no place in the fact table. It isn't lost --
-- data_quality_rejects reports it with a reason.
--
-- Incremental MERGE on transaction_id: a redelivered transaction (see
-- stg_sales' _occurrence window) is a correction, not a second row.
--
-- KNOWN LIMIT: MERGE only inserts/updates, never deletes. If a later file
-- redelivers a transaction with, say, an unparseable amount, the row drops
-- out of this select and the previous good version stays in the fact
-- table -- correct, but stale, until a full-refresh. data_quality_rejects
-- still reports the bad delivery either way, so the discrepancy is visible
-- rather than silent.

{{ config(
    materialized = 'incremental',
    incremental_strategy = 'merge',
    unique_key = 'transaction_id',
    on_schema_change = 'fail',
    cluster_by = ['date_key']
) }}

with sales as (
    select * from {{ ref('stg_sales') }}
    where reject_reason is null
)

select
    s.transaction_id::number(38, 0) as transaction_id,
    s.date_key::date                as date_key,
    s.customer_id::number(38, 0)    as customer_id,
    s.product_id::number(38, 0)     as product_id,
    s.amount::number(18, 2)         as amount
from sales s
join {{ ref('dim_customers') }} c on c.customer_id = s.customer_id
join {{ ref('dim_products') }}  p on p.product_id  = s.product_id
join {{ ref('dim_dates') }}     d on d.date_key    = s.date_key
