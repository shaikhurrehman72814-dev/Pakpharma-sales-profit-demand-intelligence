/* =====================================================================
   PakPharma - Sales, Profit & Demand Intelligence
   SKILL 1: Database Querying (SQL)      Dialect: PostgreSQL
   Input  : PakPharma_Sales_Dataset.csv (raw, dirty)
   Output : star schema (dim_product, dim_customer, dim_rep, fact_sales)
            + 8 business queries + 1 bonus query (A/B test)
   Run order: PART A (load + clean + model) -> PART B (queries)
   Techniques shown: JOIN, CTE, window functions (RANK, LAG, SUM OVER,
   NTILE, moving average), FILTER, PERCENTILE_CONT, CASE
   ===================================================================== */

/* ===================== PART A - LOAD, CLEAN, MODEL ===================== */

-- A1. Raw landing table (everything as TEXT so dirty values never fail the load)
DROP TABLE IF EXISTS sales_raw CASCADE;
CREATE TABLE sales_raw (
  order_id TEXT, order_date TEXT, city TEXT, product_name TEXT, category TEXT,
  quantity TEXT, unit_price TEXT, total_sales TEXT, cost TEXT, profit TEXT,
  customer_type TEXT, medical_rep_name TEXT, return_flag TEXT, expiry_loss TEXT,
  branch TEXT, customer_id TEXT
);
-- psql:  \copy sales_raw FROM 'PakPharma_Sales_Dataset.csv' CSV HEADER
-- pgAdmin: right-click sales_raw > Import/Export Data > CSV, Header = ON
\copy sales_raw FROM 'PakPharma_Sales_Dataset.csv' CSV HEADER

-- A2. Helper: returns NULL instead of an error for impossible dates (2025-02-30, 31/04/2025 ...)
CREATE OR REPLACE FUNCTION safe_date(t TEXT) RETURNS DATE AS $$
BEGIN
  IF t IS NULL OR t !~ '^\d{4}-\d{2}-\d{2}$' THEN RETURN NULL; END IF;
  RETURN t::date;
EXCEPTION WHEN OTHERS THEN RETURN NULL;
END; $$ LANGUAGE plpgsql IMMUTABLE;

-- A3. Cleaning view: types, trim/case fix, dedupe, bad dates, outlier prices, missing values
CREATE OR REPLACE VIEW v_sales_clean AS
WITH typed AS (
  SELECT TRIM(order_id)                                   AS order_id,
         safe_date(TRIM(order_date))                      AS order_date,
         UPPER(SUBSTR(TRIM(city),1,1)) || LOWER(SUBSTR(TRIM(city),2)) AS city,
         TRIM(product_name)                               AS product_name,
         TRIM(category)                                   AS category,
         CAST(quantity AS INT)                            AS quantity,
         CAST(unit_price AS NUMERIC(12,2))                AS unit_price,
         CAST(cost AS NUMERIC(14,2))                      AS cost,
         NULLIF(TRIM(customer_type),'')                   AS customer_type,
         COALESCE(NULLIF(TRIM(medical_rep_name),''),'Unassigned') AS rep_name,
         CASE WHEN TRIM(return_flag)='Yes' THEN 1 ELSE 0 END      AS is_returned,
         CAST(expiry_loss AS NUMERIC(14,2))               AS expiry_loss,
         NULLIF(TRIM(branch),'')                          AS branch,
         TRIM(customer_id)                                AS customer_id
  FROM sales_raw
),
dedup AS (   -- keep one row per OrderID
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_date) AS rn
  FROM typed
),
med AS (     -- median price per product = robust yardstick for outliers
  SELECT product_name,
         PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY unit_price) AS med_price
  FROM dedup WHERE rn = 1 GROUP BY product_name
)
SELECT d.order_id, d.order_date, d.city, d.product_name, d.category, d.quantity, d.unit_price,
       d.quantity * d.unit_price                               AS total_sales,   -- recomputed, never trusted
       d.cost,
       d.quantity * d.unit_price - d.cost - d.expiry_loss      AS profit,        -- recomputed
       COALESCE(d.customer_type, MAX(d.customer_type) OVER (PARTITION BY d.customer_id)) AS customer_type,
       d.rep_name, d.is_returned, d.expiry_loss,
       COALESCE(d.branch, MAX(d.branch) OVER (PARTITION BY d.customer_id))               AS branch,
       d.customer_id
FROM dedup d
JOIN med m ON m.product_name = d.product_name
WHERE d.rn = 1
  AND d.order_date BETWEEN DATE '2023-11-01' AND DATE '2026-10-31'      -- drops NULL / future / 1970 dates
  AND d.unit_price BETWEEN 0.5 * m.med_price AND 2 * m.med_price;       -- drops x10 and x0.05 price errors

-- A4. Star schema (feeds Power BI later)
DROP TABLE IF EXISTS fact_sales;
DROP TABLE IF EXISTS dim_product;
DROP TABLE IF EXISTS dim_customer;
DROP TABLE IF EXISTS dim_rep;

CREATE TABLE dim_product AS
SELECT ROW_NUMBER() OVER (ORDER BY product_name) AS product_id, product_name, category
FROM (SELECT DISTINCT product_name, category FROM v_sales_clean) x;

CREATE TABLE dim_customer AS
SELECT customer_id, MAX(customer_type) AS customer_type, MAX(city) AS city, MAX(branch) AS branch
FROM v_sales_clean GROUP BY customer_id;

CREATE TABLE dim_rep AS
SELECT ROW_NUMBER() OVER (ORDER BY rep_name) AS rep_id, rep_name
FROM (SELECT DISTINCT rep_name FROM v_sales_clean) x;

CREATE TABLE fact_sales AS
SELECT v.order_id, v.order_date, p.product_id, v.customer_id, r.rep_id,
       v.quantity, v.unit_price, v.total_sales, v.cost, v.expiry_loss, v.profit, v.is_returned
FROM v_sales_clean v
JOIN dim_product p ON p.product_name = v.product_name
JOIN dim_rep r     ON r.rep_name     = v.rep_name;

-- A5. Quick reconciliation (raw vs clean)
SELECT (SELECT COUNT(*) FROM sales_raw)                    AS raw_rows,
       (SELECT COUNT(DISTINCT order_id) FROM sales_raw)    AS raw_unique_orders,
       (SELECT COUNT(*) FROM fact_sales)                   AS clean_rows;

/* ============================ PART B - QUERIES ============================ */

/* ---- Q1. Top 10 profitable products (JOIN + RANK) ---------------------- */
SELECT RANK() OVER (ORDER BY SUM(f.profit) DESC)           AS rnk,
       p.product_name, p.category,
       SUM(f.total_sales)                                  AS total_sales,
       SUM(f.profit)                                       AS total_profit,
       ROUND(100.0 * SUM(f.profit) / SUM(f.total_sales),1) AS margin_pct
FROM fact_sales f
JOIN dim_product p ON p.product_id = f.product_id
GROUP BY p.product_name, p.category
ORDER BY total_profit DESC
LIMIT 10;

/* ---- Q2. City-wise profit + top 3 medicines per city (CTE + RANK OVER PARTITION) */
WITH city_product AS (
  SELECT c.city, p.product_name, SUM(f.profit) AS profit
  FROM fact_sales f
  JOIN dim_product  p ON p.product_id  = f.product_id
  JOIN dim_customer c ON c.customer_id = f.customer_id
  GROUP BY c.city, p.product_name
),
ranked AS (
  SELECT city, product_name, profit,
         RANK() OVER (PARTITION BY city ORDER BY profit DESC) AS rnk,
         SUM(profit) OVER (PARTITION BY city)                 AS city_profit
  FROM city_product
)
SELECT city, city_profit, rnk, product_name, profit,
       ROUND(100.0 * profit / city_profit,1) AS share_of_city_pct
FROM ranked
WHERE rnk <= 3
ORDER BY city_profit DESC, city, rnk;

/* ---- Q3a. Loss-making product x branch combinations (CTE + JOIN) ------- */
WITH bp AS (
  SELECT c.city, c.branch, p.product_name,
         COUNT(*)            AS orders,
         SUM(f.total_sales)  AS sales,
         SUM(f.cost)         AS cost,
         SUM(f.expiry_loss)  AS expiry_loss,
         SUM(f.is_returned)  AS returned_orders,
         SUM(f.profit)       AS profit
  FROM fact_sales f
  JOIN dim_product  p ON p.product_id  = f.product_id
  JOIN dim_customer c ON c.customer_id = f.customer_id
  GROUP BY c.city, c.branch, p.product_name
)
SELECT city, branch, product_name, orders, sales, expiry_loss, returned_orders, profit,
       ROUND(100.0 * profit      / NULLIF(sales,0),1) AS margin_pct,
       ROUND(100.0 * expiry_loss / NULLIF(cost,0),1)  AS expiry_pct_of_cost
FROM bp
WHERE profit < 0 OR 100.0 * profit / NULLIF(sales,0) < 5     -- loss or <5% margin
ORDER BY profit
LIMIT 20;

/* ---- Q3b. Loss leakage by product: expiry + returns (FILTER) ----------- */
SELECT p.product_name, p.category,
       COUNT(*)                                          AS orders,
       COUNT(*) FILTER (WHERE f.profit < 0)              AS loss_orders,
       SUM(f.expiry_loss)                                AS expiry_loss,
       SUM(f.cost) FILTER (WHERE f.is_returned = 1)      AS returned_cost,
       ROUND(100.0 * SUM(f.expiry_loss) / SUM(f.cost),1) AS expiry_pct_of_cost,
       ROUND(100.0 * AVG(f.is_returned),1)               AS return_rate_pct
FROM fact_sales f
JOIN dim_product p ON p.product_id = f.product_id
GROUP BY p.product_name, p.category
ORDER BY expiry_loss DESC;

/* ---- Q4. Repeat customers: tiers, purchase gap, churn risk (CTE + LAG + CASE)
        Tip: change ORDER BY to  c.last_order  and drop LIMIT to list all at-risk customers */
WITH o AS (
  SELECT customer_id, order_date, total_sales,
         LAG(order_date) OVER (PARTITION BY customer_id ORDER BY order_date) AS prev_date
  FROM fact_sales
),
cust AS (
  SELECT customer_id,
         COUNT(*)                         AS n_orders,
         SUM(total_sales)                 AS total_sales,
         MIN(order_date)                  AS first_order,
         MAX(order_date)                  AS last_order,
         ROUND(AVG(order_date - prev_date),1) AS avg_days_between_orders
  FROM o GROUP BY customer_id
)
SELECT c.customer_id, d.customer_type, d.city, d.branch,
       c.n_orders, c.total_sales, c.first_order, c.last_order, c.avg_days_between_orders,
       CASE WHEN c.n_orders >= 30 THEN 'Loyal'
            WHEN c.n_orders >= 10 THEN 'Regular'
            WHEN c.n_orders >= 2  THEN 'Occasional'
            ELSE 'One-time' END         AS customer_tier,
       DATE '2026-10-31' - c.last_order AS days_since_last_order,
       CASE WHEN DATE '2026-10-31' - c.last_order > 90 THEN 'At risk (no order 90+ days)' ELSE 'Active' END AS status
FROM cust c
JOIN dim_customer d ON d.customer_id = c.customer_id
ORDER BY c.n_orders DESC
LIMIT 25;

/* ---- Q5. Monthly trend: MoM, 3-month moving average, YoY (window functions) */
WITH m AS (
  SELECT DATE_TRUNC('month', order_date)::date AS month,
         SUM(total_sales) AS sales, SUM(profit) AS profit, COUNT(*) AS orders
  FROM fact_sales GROUP BY 1
)
SELECT month, orders, sales, profit,
       ROUND(100.0 * (sales - LAG(sales)     OVER w) / NULLIF(LAG(sales)     OVER w,0),1) AS mom_pct,
       ROUND(AVG(sales) OVER (ORDER BY month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW))    AS moving_avg_3m,
       ROUND(100.0 * (sales - LAG(sales,12)  OVER w) / NULLIF(LAG(sales,12)  OVER w,0),1) AS yoy_pct
FROM m
WINDOW w AS (ORDER BY month)
ORDER BY month;

/* ---- Q6. Medical Rep performance (CTE + RANK + share of total) --------- */
WITH rep AS (
  SELECT r.rep_name,
         COUNT(*)                          AS orders,
         SUM(f.total_sales)                AS sales,
         SUM(f.profit)                     AS profit,
         SUM(f.expiry_loss)                AS expiry_loss,
         ROUND(100.0 * AVG(f.is_returned),1) AS return_rate_pct
  FROM fact_sales f
  JOIN dim_rep r ON r.rep_id = f.rep_id
  WHERE r.rep_name <> 'Unassigned'
  GROUP BY r.rep_name
)
SELECT RANK() OVER (ORDER BY profit DESC) AS profit_rank,
       RANK() OVER (ORDER BY sales  DESC) AS sales_rank,
       rep_name, orders, sales, profit,
       ROUND(100.0 * profit / sales,1)           AS margin_pct,
       return_rate_pct, expiry_loss,
       ROUND(100.0 * sales / SUM(sales) OVER (),1) AS share_of_total_sales_pct,
       CASE NTILE(3) OVER (ORDER BY profit DESC)
            WHEN 1 THEN 'Top' WHEN 2 THEN 'Average' ELSE 'Needs coaching' END AS performance_band
FROM rep
ORDER BY profit_rank;

/* ---- Q7a. Return rate by branch (CTE + FILTER + RANK) ------------------ */
WITH b AS (
  SELECT c.city, c.branch,
         COUNT(*)                                          AS orders,
         COUNT(*) FILTER (WHERE f.is_returned = 1)         AS returned_orders,
         SUM(f.total_sales) FILTER (WHERE f.is_returned = 1) AS returned_value
  FROM fact_sales f
  JOIN dim_customer c ON c.customer_id = f.customer_id
  GROUP BY c.city, c.branch
)
SELECT city, branch, orders, returned_orders,
       ROUND(100.0 * returned_orders / orders,2) AS return_rate_pct,
       returned_value,
       RANK() OVER (ORDER BY 1.0 * returned_orders / orders DESC) AS worst_rank
FROM b
ORDER BY return_rate_pct DESC;

/* ---- Q7b. Return rate by category -------------------------------------- */
SELECT p.category,
       COUNT(*)                              AS orders,
       SUM(f.is_returned)                    AS returned_orders,
       ROUND(100.0 * AVG(f.is_returned),2)   AS return_rate_pct
FROM fact_sales f
JOIN dim_product p ON p.product_id = f.product_id
GROUP BY p.category
ORDER BY return_rate_pct DESC;

/* ---- Q8. Category profit: share + last-12-months vs previous-12-months -- */
WITH cat AS (
  SELECT p.category,
         SUM(f.profit)  AS profit,
         SUM(f.total_sales) AS sales,
         SUM(f.profit) FILTER (WHERE f.order_date >= DATE '2025-11-01')                                   AS profit_l12m,
         SUM(f.profit) FILTER (WHERE f.order_date BETWEEN DATE '2024-11-01' AND DATE '2025-10-31')        AS profit_p12m
  FROM fact_sales f
  JOIN dim_product p ON p.product_id = f.product_id
  GROUP BY p.category
)
SELECT category, sales, profit,
       ROUND(100.0 * profit / sales,1)                       AS margin_pct,
       ROUND(100.0 * profit / SUM(profit) OVER (),1)         AS share_of_profit_pct,
       profit_l12m, profit_p12m,
       ROUND(100.0 * (profit_l12m - profit_p12m) / NULLIF(profit_p12m,0),1) AS growth_pct,
       RANK() OVER (ORDER BY profit DESC)                    AS rnk
FROM cat
ORDER BY rnk;

/* ---- Q9 (BONUS, feeds Skill 3 A/B test): Karachi vs Lahore monthly sales -
   Offer launched in Karachi on 2026-05-01. Lahore = control group.        */
SELECT c.city,
       DATE_TRUNC('month', f.order_date)::date AS month,
       CASE WHEN f.order_date >= DATE '2026-05-01' THEN 'post_offer' ELSE 'pre_offer' END AS period,
       COUNT(*)           AS orders,
       SUM(f.total_sales) AS sales
FROM fact_sales f
JOIN dim_customer c ON c.customer_id = f.customer_id
WHERE c.city IN ('Karachi','Lahore')
GROUP BY c.city, DATE_TRUNC('month', f.order_date), 3
ORDER BY month, c.city;
