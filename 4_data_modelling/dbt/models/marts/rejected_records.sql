-- One row per refused source record, across all three staging models.
-- Nothing that fails validation is dropped silently -- it ends up here
-- with a reject_reason, so a discrepancy between raw and mart row counts
-- is explainable rather than a mystery.

{{ config(materialized = 'table') }}

select 'customers' as source_table, _filename as source_file, _row_number, customer_id::varchar as record_key, reject_reason
from {{ ref('stg_customers') }}
where reject_reason is not null

union all

select 'products', _filename, _row_number, product_id::varchar, reject_reason
from {{ ref('stg_products') }}
where reject_reason is not null

union all

select 'sales', _filename, _row_number, transaction_id::varchar, reject_reason
from {{ ref('stg_sales') }}
where reject_reason is not null
