-- Type 2 history for customers. strategy: check (not timestamp) because
-- the source has no updated_at -- dbt detects a change by comparing the
-- listed columns between snapshots instead.

{% snapshot customers_scd2_snapshot %}

{{ config(
    target_schema = 'analytics',
    unique_key = 'customer_id',
    strategy = 'check',
    check_cols = ['name', 'email', 'country'],
) }}

select customer_id, name, email, country
from {{ ref('stg_customers') }}
where reject_reason is null

{% endsnapshot %}
