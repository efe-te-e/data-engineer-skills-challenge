-- 3.2 Architecture — Snowflake side: storage integration, external stage,
-- COPY INTO from GCS, PII masking, and the HASH_AGG reconciliation query.

-- No stored key: Snowflake mints its own service account identity for this
-- integration. gcp_grant.sh grants THAT identity read access to the
-- bucket -- an IAM binding, nothing to rotate and nothing to leak through
-- a repo. STORAGE_ALLOWED_LOCATIONS pins the integration to one prefix, so
-- it can't be used to read anything else in the project.
CREATE STORAGE INTEGRATION IF NOT EXISTS GCS_LANDING_INTEGRATION
    TYPE = EXTERNAL_STAGE
    STORAGE_PROVIDER = GCS
    ENABLED = TRUE
    STORAGE_ALLOWED_LOCATIONS = ('gcs://sales-landing-<project_id>/sales/');

-- DESC STORAGE INTEGRATION GCS_LANDING_INTEGRATION;
-- -> copy STORAGE_GCP_SERVICE_ACCOUNT into gcp_grant.sh's SNOWFLAKE_SA_EMAIL

CREATE STAGE IF NOT EXISTS RAW.GCS_LANDING_STAGE
    STORAGE_INTEGRATION = GCS_LANDING_INTEGRATION
    URL = 'gcs://sales-landing-<project_id>/sales/'
    FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"');

COPY INTO RAW.RAW_SALES
FROM (
    SELECT $1, $2, $3, $4, $5,
           METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
    FROM @RAW.GCS_LANDING_STAGE
)
PATTERN = '.*sales.*[.]csv'
ON_ERROR = CONTINUE;
-- ...equivalent COPY INTO for RAW_CUSTOMERS / RAW_PRODUCTS

-- PII handling: email is masked by role, not by query -- unmasking is a
-- property of who's asking, so nothing downstream has to remember to
-- redact it.
CREATE MASKING POLICY IF NOT EXISTS EMAIL_MASK_POLICY AS (val VARCHAR) RETURNS VARCHAR ->
    CASE
        WHEN CURRENT_ROLE() IN ('ACCOUNTADMIN', 'PII_READER') THEN val
        ELSE REGEXP_REPLACE(val, '^[^@]+', '***')
    END;

ALTER TABLE ANALYTICS.DIM_CUSTOMERS MODIFY COLUMN EMAIL SET MASKING POLICY EMAIL_MASK_POLICY;

-- Reconciliation: row counts only catch a truncated transfer. The real
-- check is HASH_AGG over the business columns -- order-independent,
-- value-sensitive, so a shifted column or mangled encoding changes the
-- number even when the count matches. See 3.3 for the full gate.
SELECT
    'customers'                                                      AS entity,
    (SELECT COUNT(*) FROM RAW.RAW_CUSTOMERS)                         AS source_rows,
    (SELECT COUNT(*) FROM RAW.RAW_CUSTOMERS_GCS)                      AS target_rows,
    (SELECT HASH_AGG(customer_id, name, email, country) FROM RAW.RAW_CUSTOMERS)     AS source_hash,
    (SELECT HASH_AGG(customer_id, name, email, country) FROM RAW.RAW_CUSTOMERS_GCS) AS target_hash
UNION ALL
SELECT
    'products',
    (SELECT COUNT(*) FROM RAW.RAW_PRODUCTS),
    (SELECT COUNT(*) FROM RAW.RAW_PRODUCTS_GCS),
    (SELECT HASH_AGG(product_id, product_name, category, price) FROM RAW.RAW_PRODUCTS),
    (SELECT HASH_AGG(product_id, product_name, category, price) FROM RAW.RAW_PRODUCTS_GCS)
UNION ALL
SELECT
    'sales',
    (SELECT COUNT(*) FROM RAW.RAW_SALES),
    (SELECT COUNT(*) FROM RAW.RAW_SALES_GCS),
    (SELECT HASH_AGG(transaction_id, date, customer_id, product_id, amount) FROM RAW.RAW_SALES),
    (SELECT HASH_AGG(transaction_id, date, customer_id, product_id, amount) FROM RAW.RAW_SALES_GCS);
