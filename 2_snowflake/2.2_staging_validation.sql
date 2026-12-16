-- 2.2 Validation + transformation, done once the data has landed in RAW.
--
-- This is a plain SQL staging view here; Section 4 turns this into a proper
-- dbt staging model (with tests driving the same reject_reason logic from
-- declarative YAML instead of a hand-written CASE expression).
--
-- Nothing is dropped. A row that fails validation gets a reject_reason and
-- is excluded from the clean view below -- but a matching query against
-- RAW_CUSTOMERS (rows where reject_reason IS NOT NULL) still shows it, so a
-- rejected row is visible and auditable, not silently discarded.

CREATE OR REPLACE VIEW STAGING.STG_CUSTOMERS AS
WITH source AS (
    SELECT * FROM RAW.RAW_CUSTOMERS
),

validated AS (
    SELECT
        TRY_TO_NUMBER(s.CUSTOMER_ID)        AS customer_id,
        NULLIF(TRIM(s.NAME), '')            AS name,
        LOWER(TRIM(s.EMAIL))                AS email,
        TRIM(s.COUNTRY)                     AS country_raw,
        ANALYTICS.COUNTRY_ISO3(TRIM(s.COUNTRY)) AS country_iso3,
        s._FILENAME, s._ROW_NUMBER, s._LOADED_AT,
        CASE
            WHEN TRY_TO_NUMBER(s.CUSTOMER_ID) IS NULL        THEN 'invalid_customer_id'
            WHEN NULLIF(TRIM(s.NAME), '') IS NULL            THEN 'missing_name'
            WHEN s.COUNTRY IS NOT NULL
                 AND ANALYTICS.COUNTRY_ISO3(TRIM(s.COUNTRY)) IS NULL THEN 'unmapped_country'
            ELSE NULL
        END AS reject_reason
    FROM source s
)

SELECT customer_id, name, email, country_iso3 AS country,
       _FILENAME, _ROW_NUMBER, _LOADED_AT
FROM validated
WHERE reject_reason IS NULL;

-- Rejects, for the data-quality table (Section 4):
-- SELECT *, reject_reason FROM validated WHERE reject_reason IS NOT NULL;
