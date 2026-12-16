-- 4.1 Modelling — alternative to the dbt snapshot (customers_scd2_snapshot):
-- the same Type-2 customer history expressed as a Snowflake Dynamic Table.
-- Not wired into the dbt project; kept here for reference alongside the
-- trade-off discussion in 4.1_modelling.md.
--
-- Unlike a dbt snapshot, this refreshes on Snowflake's own schedule
-- (TARGET_LAG) rather than depending on a dbt build actually running --
-- at the cost of not being a first-class dbt model (no ref(), no dbt
-- tests the same way as the rest of this project).

CREATE DYNAMIC TABLE IF NOT EXISTS ANALYTICS.CUSTOMERS_SCD2_DT
    TARGET_LAG = '1 hour'
    WAREHOUSE  = COMPUTE_WH
AS
with current_version as (
    select
        customer_id,
        name,
        email,
        country,
        _loaded_at as valid_from
    from RAW.RAW_CUSTOMERS
    where reject_reason is null
)
select
    customer_id,
    name,
    email,
    country,
    valid_from,
    -- next row for the same customer closes this one out; NULL means
    -- "still current" -- the same shape dbt's dbt_valid_from/dbt_valid_to
    -- give the snapshot version.
    lead(valid_from) over (
        partition by customer_id order by valid_from
    ) as valid_to
from current_version;

-- Equivalent point-in-time join to the one used against the dbt
-- snapshot in 4.1_modelling.md:
-- join ANALYTICS.CUSTOMERS_SCD2_DT c
--   on  c.customer_id = f.customer_id
--   and f.date_key >= c.valid_from
--   and f.date_key <  coalesce(c.valid_to, '9999-12-31')
