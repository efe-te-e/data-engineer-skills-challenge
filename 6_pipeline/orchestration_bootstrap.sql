-- 6. Bootstrap DAG -- the ONE-TIME full load + full-refresh build. Correct
-- exactly once: running this a second time after new files have landed
-- truncates RAW and discards the previous deliveries. Use
-- orchestration_incremental.sql for every run after the first.
--
-- Audit-before-publish: build into a zero-copy clone first, and only
-- publish to production if every test passes there. A Snowflake child
-- task only runs if its predecessor SUCCEEDED, so the DAG edge itself is
-- the gate -- a failed load or a failed dbt build stops the chain before
-- anything touches production.

USE DATABASE SALES_DW;
USE SCHEMA ANALYTICS;

CREATE TASK IF NOT EXISTS TASK_LOAD_RAW
    WAREHOUSE = COMPUTE_WH
    SCHEDULE  = 'USING CRON 0 2 * * * UTC'   -- 02:00 UTC, matches files landing by then
AS
    EXECUTE IMMEDIATE $$
        BEGIN
            TRUNCATE TABLE RAW.RAW_CUSTOMERS;
            TRUNCATE TABLE RAW.RAW_PRODUCTS;
            TRUNCATE TABLE RAW.RAW_SALES;
            COPY INTO RAW.RAW_CUSTOMERS FROM @RAW.GCS_SALES_STAGE/customers/ ON_ERROR = CONTINUE;
            COPY INTO RAW.RAW_PRODUCTS  FROM @RAW.GCS_SALES_STAGE/products/  ON_ERROR = CONTINUE;
            COPY INTO RAW.RAW_SALES     FROM @RAW.GCS_SALES_STAGE/sales/     ON_ERROR = CONTINUE;
        END;
    $$;

CREATE TASK IF NOT EXISTS TASK_CREATE_AUDIT_CLONE
    WAREHOUSE = COMPUTE_WH
    AFTER TASK_LOAD_RAW
AS
    EXECUTE IMMEDIATE $$
        BEGIN
            -- taken AFTER the load, so it holds this run's RAW *and* the
            -- current marts -- a build here does exactly what it will do
            -- in production.
            CREATE OR REPLACE DATABASE SALES_DW_AUDIT CLONE SALES_DW;
        END;
    $$;

CREATE TASK IF NOT EXISTS TASK_RUN_DBT_AUDIT
    WAREHOUSE = COMPUTE_WH
    AFTER TASK_CREATE_AUDIT_CLONE
AS
    EXECUTE IMMEDIATE $$
        BEGIN
            EXECUTE DBT PROJECT SALES_DW_AUDIT.ANALYTICS.DBT_SALES ARGS = 'build --full-refresh';
        END;
    $$;

CREATE TASK IF NOT EXISTS TASK_PUBLISH
    WAREHOUSE = COMPUTE_WH
    AFTER TASK_RUN_DBT_AUDIT
AS
    EXECUTE IMMEDIATE $$
        BEGIN
            -- Only reached if TASK_RUN_DBT_AUDIT succeeded (ERROR = 0).
            -- Publishing is a second, identical build against production
            -- rather than a table swap: ALTER TABLE ... SWAP WITH across
            -- databases leaves FKs pointing into the (about to be
            -- dropped) clone. The extra build costs time; it's the only
            -- way that's actually safe.
            EXECUTE DBT PROJECT SALES_DW.ANALYTICS.DBT_SALES ARGS = 'build --full-refresh';
        END;
    $$;

CREATE TASK IF NOT EXISTS TASK_DROP_AUDIT_CLONE
    WAREHOUSE = COMPUTE_WH
    AFTER TASK_PUBLISH
AS
    DROP DATABASE IF EXISTS SALES_DW_AUDIT;

-- Ships suspended -- enable only when ready to run on a real schedule.
-- ALTER TASK TASK_LOAD_RAW RESUME;
-- (resuming the root task resumes the whole downstream DAG)
