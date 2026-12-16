-- 3.2 Architecture — alternative approaches considered but not taken as
-- the main design. Not wired into the pipeline; kept here for reference
-- alongside the trade-off discussion in 3.2_architecture.md.

-- ============================================================
-- Alternative 1: external table over GCS instead of COPY INTO.
-- Exposes the landing bucket as a queryable object without physically
-- loading it into RAW -- trades COPY's lineage columns and load latency
-- for lower storage cost and a simpler ingestion step.
-- ============================================================

CREATE EXTERNAL TABLE IF NOT EXISTS RAW.SALES_EXTERNAL (
    filename   VARCHAR AS METADATA$FILENAME,
    file_row   NUMBER  AS METADATA$FILE_ROW_NUMBER,
    raw_line   VARIANT AS (VALUE)
)
LOCATION = @RAW.GCS_LANDING_STAGE/sales/
AUTO_REFRESH = TRUE
FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"');

-- Query it like any other table; Snowflake re-reads the GCS objects it
-- hasn't cached rather than storing a copy:
-- SELECT raw_line FROM RAW.SALES_EXTERNAL WHERE filename LIKE '%2026-12%';

-- ============================================================
-- Alternative 2: fail-fast validation at COPY time instead of
-- land-everything-as-VARCHAR-then-filter-in-staging.
-- ============================================================

-- Typed target columns are required for VALIDATION_MODE to have
-- something to validate against -- contrast with RAW_CUSTOMERS in
-- 2.2_load_raw.sql, which lands every column as VARCHAR on purpose.
CREATE TABLE IF NOT EXISTS RAW.RAW_CUSTOMERS_STRICT (
    CUSTOMER_ID NUMBER, NAME VARCHAR, EMAIL VARCHAR, COUNTRY VARCHAR
);

-- Dry run: returns the rows that would fail, without loading anything.
-- COPY INTO RAW.RAW_CUSTOMERS_STRICT
-- FROM @RAW.GCS_LANDING_STAGE/customers/
-- FILE_FORMAT = (FORMAT_NAME = CSV_RAW_FORMAT)
-- VALIDATION_MODE = 'RETURN_ERRORS';

-- Real load: bad rows are rejected before they ever reach RAW, rather
-- than landing and being filtered out downstream.
-- COPY INTO RAW.RAW_CUSTOMERS_STRICT
-- FROM @RAW.GCS_LANDING_STAGE/customers/
-- FILE_FORMAT = (FORMAT_NAME = CSV_RAW_FORMAT)
-- ON_ERROR = CONTINUE;

-- ============================================================
-- Alternative 3: tag-based masking instead of a direct column grant.
-- Scales better once there's more than one PII column to manage --
-- new PII columns just get tagged, with no change to the policy itself.
-- ============================================================

CREATE TAG IF NOT EXISTS ANALYTICS.PII_TAG;

-- Same masking logic as EMAIL_MASK_POLICY in snowflake_external_stage.sql,
-- attached to the tag instead of to one specific column:
CREATE MASKING POLICY IF NOT EXISTS ANALYTICS.PII_TAG_MASK AS (val VARCHAR) RETURNS VARCHAR ->
    CASE
        WHEN CURRENT_ROLE() IN ('ACCOUNTADMIN', 'PII_READER') THEN val
        ELSE REGEXP_REPLACE(val, '^[^@]+', '***')
    END;

ALTER TAG ANALYTICS.PII_TAG SET MASKING POLICY ANALYTICS.PII_TAG_MASK;

-- Tagging a column is now all that's needed to mask it -- no DDL against
-- the masking policy itself required as new PII columns show up:
-- ALTER TABLE ANALYTICS.DIM_CUSTOMERS MODIFY COLUMN EMAIL SET TAG ANALYTICS.PII_TAG = 'email';
