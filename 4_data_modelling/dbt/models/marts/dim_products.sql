-- Grain: one product, current state (Type 1). price is the CURRENT list
-- price -- it cannot reconstruct historical revenue; fact_sales.amount is
-- what was actually charged.

{{ config(
    materialized = 'incremental',
    incremental_strategy = 'merge',
    unique_key = 'product_id',
    on_schema_change = 'fail'
) }}

select
    product_id,
    product_name,
    category,
    price,
    _loaded_at
from {{ ref('stg_products') }}
where reject_reason is null

{% if is_incremental() %}
  and _loaded_at > (select coalesce(max(_loaded_at), '1900-01-01') from {{ this }})
{% endif %}
