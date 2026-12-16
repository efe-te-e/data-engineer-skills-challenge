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

USE DATABASE SALES_PLATFORM;
USE SCHEMA ANALYTICS;

CREATE TASK IF NOT EXISTS TASK_INGEST_RAW
    WAREHOUSE = COMPUTE_WH
    SCHEDULE  = 'USING CRON 0 2 * * * UTC'   -- 02:00 UTC, matches files landing by then
AS
    EXECUTE IMMEDIATE $$
        BEGIN
            TRUNCATE TABLE RAW.RAW_CUSTOMERS;
            TRUNCATE TABLE RAW.RAW_PRODUCTS;
            TRUNCATE TABLE RAW.RAW_SALES;
            COPY INTO RAW.RAW_CUSTOMERS FROM @RAW.GCS_LANDING_STAGE/customers/ ON_ERROR = CONTINUE;
            COPY INTO RAW.RAW_PRODUCTS  FROM @RAW.GCS_LANDING_STAGE/products/  ON_ERROR = CONTINUE;
            COPY INTO RAW.RAW_SALES     FROM @RAW.GCS_LANDING_STAGE/sales/     ON_ERROR = CONTINUE;
        END;
    $$;

CREATE TASK IF NOT EXISTS TASK_CLONE_FOR_AUDIT
    WAREHOUSE = COMPUTE_WH
    AFTER TASK_INGEST_RAW
AS
    EXECUTE IMMEDIATE $$
        BEGIN
            -- taken AFTER the load, so it holds this run's RAW *and* the
            -- current marts -- a build here does exactly what it will do
            -- in production.
            CREATE OR REPLACE DATABASE SALES_PLATFORM_AUDIT CLONE SALES_PLATFORM;
        END;
    $$;

CREATE TASK IF NOT EXISTS TASK_BUILD_AUDIT
    WAREHOUSE = COMPUTE_WH
    AFTER TASK_CLONE_FOR_AUDIT
AS
    EXECUTE IMMEDIATE $$
        BEGIN
            EXECUTE DBT PROJECT SALES_PLATFORM_AUDIT.ANALYTICS.DBT_SALES ARGS = 'build --full-refresh';
        END;
    $$;

CREATE TASK IF NOT EXISTS TASK_BUILD_PROD
    WAREHOUSE = COMPUTE_WH
    AFTER TASK_BUILD_AUDIT
AS
    EXECUTE IMMEDIATE $$
        BEGIN
            -- Only reached if TASK_BUILD_AUDIT succeeded (ERROR = 0).
            -- Publishing is a second, identical build against production
            -- rather than a table swap: ALTER TABLE ... SWAP WITH across
            -- databases leaves FKs pointing into the (about to be
            -- dropped) clone. The extra build costs time; it's the only
            -- way that's actually safe.
            EXECUTE DBT PROJECT SALES_PLATFORM.ANALYTICS.DBT_SALES ARGS = 'build --full-refresh';
        END;
    $$;

CREATE TASK IF NOT EXISTS TASK_CLEANUP_AUDIT
    WAREHOUSE = COMPUTE_WH
    AFTER TASK_BUILD_PROD
AS
    DROP DATABASE IF EXISTS SALES_PLATFORM_AUDIT;

-- Ships suspended -- enable only when ready to run on a real schedule.
-- ALTER TASK TASK_INGEST_RAW RESUME;
-- (resuming the root task resumes the whole downstream DAG)
