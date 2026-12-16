-- 6. Coding automation — alternative to the database-level clone/drop
-- used in orchestration_bootstrap.sql / orchestration_incremental.sql:
-- clone and swap only the ANALYTICS schema. Not wired into either task
-- DAG; kept here for reference alongside the trade-off discussion in
-- 6_pipeline/README.md.
--
-- Cheaper than a full-database clone (RAW isn't re-cloned just to
-- re-test ANALYTICS) and the swap itself is metadata-only, but it only
-- gates ANALYTICS -- a bad RAW load isn't caught by this version of the
-- safety net the way the database-level clone catches it.

USE DATABASE SALES_PLATFORM;

-- 1. Clone just the schema under test.
CREATE OR REPLACE SCHEMA ANALYTICS_AUDIT CLONE ANALYTICS;

-- 2. Build and test against the clone.
-- EXECUTE DBT PROJECT SALES_PLATFORM.ANALYTICS_AUDIT.DBT_SALES ARGS = 'build --full-refresh';

-- 3. Only reached if the audit build succeeded (ERROR = 0). The swap
-- exchanges the two schemas' metadata pointers -- no data is copied,
-- and it's atomic, so there's no window where ANALYTICS is half-built.
ALTER SCHEMA ANALYTICS SWAP WITH ANALYTICS_AUDIT;

-- 4. ANALYTICS_AUDIT now holds what used to be production -- drop it
-- once satisfied with the result.
DROP SCHEMA IF EXISTS ANALYTICS_AUDIT;
