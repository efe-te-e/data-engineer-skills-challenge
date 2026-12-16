-- 2.1 Schema design -- classic star schema.
--
-- Snowflake never enforces PRIMARY KEY / FOREIGN KEY at the row level, but
-- Uniqueness and not null enforcement are appropriate for a clean star schema
-- design and useful for dbt and BI tools to easily infer the schema.
--
-- If we want to incorporate clone lineage and time travel history, we must use
-- CREATE TABLE IF NOT EXISTS instead of CREATE and REPLACE that drops and 
-- recreates the object.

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

-- Given the volumes described in Section 3 200M rows, growing ~5M/month) is 
-- worth considering to add CLUSTER BY (DATE_KEY) on FACT_SALES once it's at 
-- real scale, since almost every query here (2.3's monthly trend, 3's reconciliation) 
-- filters or groups by date, that keeping pruning effective instead of relying 
-- on natural load-order clustering.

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
