-- Grain: one calendar day. Generated, not sourced from RAW -- a date
-- dimension doesn't have a "source system", it's derived. Built once as a
-- table (not incremental) over a fixed range wide enough to cover the
-- source data plus headroom for new transactions.

{{ config(materialized = 'table') }}

with spine as (
    {{ dbt_utils.date_spine(
        datepart = "day",
        start_date = "to_date('2000-01-01')",
        end_date = "to_date('2034-12-31')"
    ) }}
)

select
    cast(date_day as date) as date_key,
    year(date_day)          as year,
    month(date_day)         as month,
    day(date_day)           as day
from spine
