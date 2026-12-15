-- 2.1 Schema design -- classic star schema.
--
-- Snowflake never enforces PRIMARY KEY / FOREIGN KEY at the row level, but
-- declaring them is still useful: dbt and BI tools read this metadata to
-- infer the star automatically, and INFORMATION_SCHEMA documents intent even
-- though nothing here is checked on INSERT.
--
-- CREATE TABLE IF NOT EXISTS is used consistently (not CREATE OR REPLACE):
-- OR REPLACE drops and recreates the object, which throws away Time Travel
-- history and clone lineage on it -- see 2.4 for why that matters.

CREATE TABLE IF NOT EXISTS DIM_CUSTOMERS (
    CUSTOMER_ID NUMBER   NOT NULL,
    NAME        VARCHAR  NOT NULL,
    EMAIL       VARCHAR,
    COUNTRY     VARCHAR,
    CONSTRAINT PK_DIM_CUSTOMERS PRIMARY KEY (CUSTOMER_ID)
);

CREATE TABLE IF NOT EXISTS DIM_PRODUCTS (
    PRODUCT_ID   NUMBER   NOT NULL,
    PRODUCT_NAME VARCHAR  NOT NULL,
    CATEGORY     VARCHAR,
    PRICE        NUMBER,
    CONSTRAINT PK_DIM_PRODUCTS PRIMARY KEY (PRODUCT_ID)
);

CREATE TABLE IF NOT EXISTS DIM_DATES (
    DATE_KEY DATE   NOT NULL,
    YEAR     NUMBER NOT NULL,
    MONTH    NUMBER NOT NULL,
    DAY      NUMBER NOT NULL,
    CONSTRAINT PK_DIM_DATES PRIMARY KEY (DATE_KEY)
);

-- CLUSTER BY (DATE_KEY): a no-op at this exercise's row count (everything
-- fits in one micro-partition), but worth declaring for the volumes assumed
-- in Section 3 (~200M rows, growing ~5M/month). Almost every query here
-- (2.3's monthly trend, Section 3's reconciliation) filters or groups by
-- date, so keeping pruning effective matters once the table is actually
-- bigger than one partition.
CREATE TABLE IF NOT EXISTS FACT_SALES (
    TRANSACTION_ID NUMBER NOT NULL,
    DATE_KEY       DATE   NOT NULL,
    CUSTOMER_ID    NUMBER NOT NULL,
    PRODUCT_ID     NUMBER NOT NULL,
    AMOUNT         NUMBER NOT NULL,
    CONSTRAINT PK_FACT_SALES      PRIMARY KEY (TRANSACTION_ID),
    CONSTRAINT FK_FACT_SALES_DATE FOREIGN KEY (DATE_KEY)    REFERENCES DIM_DATES(DATE_KEY),
    CONSTRAINT FK_FACT_SALES_CUST FOREIGN KEY (CUSTOMER_ID) REFERENCES DIM_CUSTOMERS(CUSTOMER_ID),
    CONSTRAINT FK_FACT_SALES_PROD FOREIGN KEY (PRODUCT_ID)  REFERENCES DIM_PRODUCTS(PRODUCT_ID)
)
CLUSTER BY (DATE_KEY);
