-- 2.3 Query optimization

-- Total sales revenue per product category.
SELECT
    p.category,
    SUM(f.amount) AS revenue
FROM fact_sales f
JOIN dim_products p ON p.product_id = f.product_id
GROUP BY p.category
ORDER BY revenue DESC;

-- Top 5 customers by total purchase amount.
-- Aggregate and LIMIT 5 *before* joining to dim_customers, so the join only
-- ever processes 5 rows instead of the full customer base.
WITH customer_totals AS (
    SELECT
        customer_id,
        COUNT(*)    AS transactions,
        SUM(amount) AS total_purchase
    FROM fact_sales
    GROUP BY customer_id
    ORDER BY total_purchase DESC
    LIMIT 5
)
SELECT t.customer_id, c.name, c.country, t.transactions, t.total_purchase
FROM customer_totals t
JOIN dim_customers c ON c.customer_id = t.customer_id
ORDER BY t.total_purchase DESC;

-- Monthly sales trend for the last 12 months.
-- Filtering date_key to a bounded window before the join/aggregation lets
-- Snowflake prune micro-partitions by date range instead of scanning the
-- whole fact table -- this is also what the CLUSTER BY (date_key) in 2.1
-- is there to keep effective as the table grows.
SELECT
    d.year,
    d.month,
    COUNT(*)               AS transactions,
    SUM(f.amount)           AS revenue,
    ROUND(AVG(f.amount), 2) AS avg_transaction
FROM fact_sales f
JOIN dim_dates d ON d.date_key = f.date_key
WHERE f.date_key >  DATEADD(month, -12, CURRENT_DATE())
  AND f.date_key <= CURRENT_DATE()
GROUP BY d.year, d.month
ORDER BY d.year, d.month;
