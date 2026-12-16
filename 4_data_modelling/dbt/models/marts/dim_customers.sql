-- Grain: one customer, current state (Type 1). customers_scd2_snapshot (a dbt
-- snapshot, see snapshots/) carries the point-in-time history this table
-- doesn't.

{{ config(
    materialized = 'incremental',
    incremental_strategy = 'merge',
    unique_key = 'customer_id',
    on_schema_change = 'fail'
) }}

select
    customer_id,
    name,
    email,
    country,
    _loaded_at
from {{ ref('stg_customers') }}
where reject_reason is null

{% if is_incremental() %}
  and _loaded_at > (select coalesce(max(_loaded_at), '1900-01-01') from {{ this }})
{% endif %}
