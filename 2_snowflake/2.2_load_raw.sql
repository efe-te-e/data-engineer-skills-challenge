-- 2.2 Data loading -- land everything untyped, validate and transform downstream.
--
-- Approach: every column lands as VARCHAR in RAW, so a type error can never
-- fail the COPY -- a bad value is quarantined later, in staging, where it
-- gets an explicit reject_reason instead of silently failing the load.
-- Lineage columns (_filename, _row_number, _loaded_at) travel with every row.

USE WAREHOUSE COMPUTE_WH;
CREATE DATABASE IF NOT EXISTS SALES_PLATFORM;
USE DATABASE SALES_PLATFORM;
CREATE SCHEMA IF NOT EXISTS RAW;
CREATE SCHEMA IF NOT EXISTS STAGING;
CREATE SCHEMA IF NOT EXISTS ANALYTICS;

USE SCHEMA RAW;

CREATE OR REPLACE FILE FORMAT CSV_RAW_FORMAT
    TYPE = CSV
    SKIP_HEADER = 1
    FIELD_OPTIONALLY_ENCLOSED_BY = '"'
    EMPTY_FIELD_AS_NULL = TRUE;

CREATE OR REPLACE STAGE RAW_LOAD_STAGE FILE_FORMAT = CSV_RAW_FORMAT;

-- PUT 'file://customers.csv' @RAW_LOAD_STAGE AUTO_COMPRESS = TRUE OVERWRITE = TRUE;
-- PUT 'file://products.csv'  @RAW_LOAD_STAGE AUTO_COMPRESS = TRUE OVERWRITE = TRUE;
-- PUT 'file://sales.csv'     @RAW_LOAD_STAGE AUTO_COMPRESS = TRUE OVERWRITE = TRUE;

CREATE TABLE IF NOT EXISTS RAW_CUSTOMERS (
    CUSTOMER_ID VARCHAR, NAME VARCHAR, EMAIL VARCHAR, COUNTRY VARCHAR,
    _FILENAME VARCHAR, _ROW_NUMBER NUMBER, _LOADED_AT TIMESTAMP_NTZ
);

CREATE TABLE IF NOT EXISTS RAW_PRODUCTS (
    PRODUCT_ID VARCHAR, PRODUCT_NAME VARCHAR, CATEGORY VARCHAR, PRICE VARCHAR,
    _FILENAME VARCHAR, _ROW_NUMBER NUMBER, _LOADED_AT TIMESTAMP_NTZ
);

CREATE TABLE IF NOT EXISTS RAW_SALES (
    TRANSACTION_ID VARCHAR, DATE VARCHAR, CUSTOMER_ID VARCHAR,
    PRODUCT_ID VARCHAR, AMOUNT VARCHAR,
    _FILENAME VARCHAR, _ROW_NUMBER NUMBER, _LOADED_AT TIMESTAMP_NTZ
);

COPY INTO RAW_CUSTOMERS
FROM (
    SELECT $1, $2, $3, $4,
           METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
    FROM @RAW_LOAD_STAGE/customers.csv.gz
)
FILE_FORMAT = (FORMAT_NAME = CSV_RAW_FORMAT)
ON_ERROR = CONTINUE;

COPY INTO RAW_PRODUCTS
FROM (
    SELECT $1, $2, $3, $4,
           METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
    FROM @RAW_LOAD_STAGE/products.csv.gz
)
FILE_FORMAT = (FORMAT_NAME = CSV_RAW_FORMAT)
ON_ERROR = CONTINUE;

COPY INTO RAW_SALES
FROM (
    SELECT $1, $2, $3, $4, $5,
           METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
    FROM @RAW_LOAD_STAGE/sales.csv.gz
)
FILE_FORMAT = (FORMAT_NAME = CSV_RAW_FORMAT)
ON_ERROR = CONTINUE;

-- Country -> ISO alpha-3, as an in-warehouse Python UDF rather than a
-- hand-maintained lookup table: pycountry ships the official ISO 3166
-- tables, so the mapping is backed by a maintained standard instead of a
-- table someone has to keep in sync as new country-name variants show up
-- in source data. Returns NULL when a name doesn't resolve; the staging
-- layer below decides what that means for the row (reject_reason).
CREATE OR REPLACE FUNCTION ANALYTICS.COUNTRY_ISO3(country STRING)
RETURNS STRING
LANGUAGE PYTHON
RUNTIME_VERSION = '3.11'
PACKAGES = ('pycountry')
HANDLER = 'to_iso3'
AS
$$
import pycountry

# ISO 3166 has no entry under common short forms.
ALIASES = {"UK": "GBR"}

def to_iso3(country):
    if country is None:
        return None
    name = country.strip()
    if name in ALIASES:
        return ALIASES[name]
    try:
        return pycountry.countries.lookup(name).alpha_3
    except LookupError:
        return None
$$;

SELECT 'RAW_CUSTOMERS' AS table_name, COUNT(*) AS row_count FROM RAW_CUSTOMERS
UNION ALL SELECT 'RAW_PRODUCTS', COUNT(*) FROM RAW_PRODUCTS
UNION ALL SELECT 'RAW_SALES',    COUNT(*) FROM RAW_SALES
ORDER BY table_name;
