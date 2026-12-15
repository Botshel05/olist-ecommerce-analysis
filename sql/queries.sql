-- Olist e-commerce analysis (SQLite)
-- Database: data/processed/olist.db   Main table: order_facts (one row per order)
-- Build it with: python src/load_data.py
--
-- NOTES
--  * Money is in Brazilian reais (BRL). "Revenue" here means product sales
--    (sum of item prices), excluding freight.
--  * Analysis window: delivered orders purchased January 2017 to August 2018.
--    The months before and after have very few orders (324 in October 2016,
--    16 or fewer in each of the others).
--  * customer_id is unique per order. Use customer_unique_id to follow a
--    person across orders.


-- 0. DATA CHECKS -----------------------------------------------------------

-- Orders by status
SELECT order_status, COUNT(*) AS orders
FROM order_facts
GROUP BY order_status
ORDER BY orders DESC;

-- Orders per month (shows the sparse months at both ends)
SELECT purchase_month, COUNT(*) AS orders
FROM order_facts
GROUP BY purchase_month
ORDER BY purchase_month;

-- Missing values in the joined fields
SELECT COUNT(*)                       AS orders,
       SUM(items_value IS NULL)       AS no_items,
       SUM(payment_value IS NULL)     AS no_payment,
       SUM(review_score IS NULL)      AS no_review,
       SUM(order_status = 'delivered'
           AND order_delivered_customer_date IS NULL) AS delivered_no_date
FROM order_facts;


-- Q1. How did monthly revenue and orders grow? ------------------------------
SELECT purchase_month,
       COUNT(*)                        AS orders,
       ROUND(SUM(items_value), 0)      AS revenue,
       ROUND(AVG(items_value), 2)      AS avg_order_value
FROM order_facts
WHERE order_status = 'delivered'
  AND purchase_month BETWEEN '2017-01' AND '2018-08'
GROUP BY purchase_month
ORDER BY purchase_month;


-- Q2. Which product categories bring in the most revenue? -------------------
SELECT p.category,
       COUNT(DISTINCT i.order_id)      AS orders,
       ROUND(SUM(i.price), 0)          AS revenue,
       ROUND(100.0 * SUM(i.price) / (SELECT SUM(i2.price)
                                       FROM order_items i2
                                       JOIN order_facts f2 ON f2.order_id = i2.order_id
                                      WHERE f2.order_status = 'delivered'
                                        AND f2.purchase_month BETWEEN '2017-01' AND '2018-08'), 1) AS pct_revenue,
       ROUND(AVG(i.price), 2)          AS avg_item_price
FROM order_items i
JOIN order_facts f ON f.order_id = i.order_id
JOIN products p    ON p.product_id = i.product_id
WHERE f.order_status = 'delivered'
  AND f.purchase_month BETWEEN '2017-01' AND '2018-08'
GROUP BY p.category
ORDER BY revenue DESC
LIMIT 15;


-- Q3. Does late delivery hurt review scores? --------------------------------
SELECT CASE
         WHEN days_vs_estimate <= -10 THEN '1. 10+ days early'
         WHEN days_vs_estimate <= 0   THEN '2. 0-9 days early'
         WHEN days_vs_estimate <= 7   THEN '3. 1-7 days late'
         ELSE                              '4. 8+ days late'
       END                             AS delivery,
       COUNT(*)                        AS orders,
       ROUND(AVG(review_score), 2)     AS avg_review,
       ROUND(100.0 * AVG(review_score <= 2), 1) AS pct_1_or_2_stars
FROM order_facts
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL
  AND review_score IS NOT NULL
  AND purchase_month BETWEEN '2017-01' AND '2018-08'
GROUP BY delivery
ORDER BY delivery;


-- Q4. Which states have the slowest and latest deliveries? ------------------
SELECT customer_state,
       COUNT(*)                        AS orders,
       ROUND(AVG(delivery_days), 1)    AS avg_delivery_days,
       ROUND(100.0 * AVG(is_late), 1)  AS pct_late,
       ROUND(100.0 * SUM(freight_value) / SUM(items_value), 1) AS freight_pct_of_value,
       ROUND(AVG(review_score), 2)     AS avg_review
FROM order_facts
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL
  AND purchase_month BETWEEN '2017-01' AND '2018-08'
GROUP BY customer_state
ORDER BY avg_delivery_days DESC;


-- Q5. How many customers come back? ----------------------------------------
WITH per_customer AS (
    SELECT customer_unique_id, COUNT(*) AS orders
    FROM order_facts
    WHERE order_status = 'delivered'
      AND purchase_month BETWEEN '2017-01' AND '2018-08'
    GROUP BY customer_unique_id
)
SELECT COUNT(*)                                    AS customers,
       SUM(orders > 1)                             AS repeat_customers,
       ROUND(100.0 * SUM(orders > 1) / COUNT(*), 2) AS pct_repeat
FROM per_customer;


-- Q5b. Monthly cohort retention ---------------------------------------------
-- Cohort = month of a customer's first delivered order. Share of each cohort
-- that ordered again 1, 2, 3 ... months later.
WITH o AS (
    SELECT customer_unique_id, purchase_month
    FROM order_facts
    WHERE order_status = 'delivered'
      AND purchase_month BETWEEN '2017-01' AND '2018-08'
),
first AS (
    SELECT customer_unique_id, MIN(purchase_month) AS cohort
    FROM o GROUP BY customer_unique_id
),
activity AS (
    SELECT DISTINCT f.cohort, o.customer_unique_id,
           (CAST(substr(o.purchase_month, 1, 4) AS INT) - CAST(substr(f.cohort, 1, 4) AS INT)) * 12
         + (CAST(substr(o.purchase_month, 6, 2) AS INT) - CAST(substr(f.cohort, 6, 2) AS INT)) AS month_no
    FROM o JOIN first f USING (customer_unique_id)
),
sizes AS (
    SELECT cohort, COUNT(*) AS cohort_size FROM first GROUP BY cohort
)
SELECT a.cohort, s.cohort_size, a.month_no,
       COUNT(*) AS active_customers,
       ROUND(100.0 * COUNT(*) / s.cohort_size, 2) AS pct_retained
FROM activity a JOIN sizes s USING (cohort)
WHERE a.month_no BETWEEN 1 AND 6
GROUP BY a.cohort, a.month_no
ORDER BY a.cohort, a.month_no;


-- Q6. RFM segments ----------------------------------------------------------
-- Recency (days since last order, measured from 2018-09-01), frequency
-- (orders) and monetary value (total spend). Because 97% of customers order
-- once, segments are based on recency and spend. The notebook does the same
-- in pandas and adds the charts.
WITH c AS (
    SELECT customer_unique_id,
           julianday('2018-09-01') - julianday(MAX(order_purchase_timestamp)) AS recency_days,
           COUNT(*)          AS frequency,
           SUM(items_value)  AS monetary
    FROM order_facts
    WHERE order_status = 'delivered'
      AND purchase_month BETWEEN '2017-01' AND '2018-08'
    GROUP BY customer_unique_id
),
scored AS (
    SELECT *,
           NTILE(3) OVER (ORDER BY recency_days DESC) AS r_score,  -- 3 = most recent
           NTILE(3) OVER (ORDER BY monetary)          AS m_score   -- 3 = highest spend
    FROM c
)
SELECT CASE
         WHEN frequency > 1                  THEN 'Repeat buyers'
         WHEN r_score = 3 AND m_score = 3    THEN 'Recent big spenders'
         WHEN r_score = 3                    THEN 'Recent, low spend'
         WHEN m_score = 3                    THEN 'Lapsed big spenders'
         ELSE                                     'Lapsed, low spend'
       END                                 AS segment,
       COUNT(*)                            AS customers,
       ROUND(AVG(recency_days), 0)         AS avg_recency_days,
       ROUND(AVG(monetary), 0)             AS avg_spend,
       ROUND(100.0 * SUM(monetary) / (SELECT SUM(monetary) FROM c), 1) AS pct_revenue
FROM scored
GROUP BY segment
ORDER BY pct_revenue DESC;


-- Q7. How do customers pay? -------------------------------------------------
SELECT payment_type,
       COUNT(*)                                AS orders,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_orders,
       ROUND(AVG(payment_value), 2)            AS avg_payment,
       ROUND(AVG(installments), 1)             AS avg_installments
FROM order_facts
WHERE order_status = 'delivered'
  AND payment_type IS NOT NULL
  AND purchase_month BETWEEN '2017-01' AND '2018-08'
GROUP BY payment_type
ORDER BY orders DESC;

-- Credit card orders: does order value rise with the number of instalments?
SELECT CASE WHEN installments <= 1 THEN '1'
            WHEN installments <= 3 THEN '2-3'
            WHEN installments <= 6 THEN '4-6'
            ELSE '7+' END                      AS installments,
       COUNT(*)                                AS orders,
       ROUND(AVG(payment_value), 2)            AS avg_payment
FROM order_facts
WHERE order_status = 'delivered'
  AND payment_type = 'credit_card'
  AND purchase_month BETWEEN '2017-01' AND '2018-08'
GROUP BY 1
ORDER BY MIN(installments);

-- Q8. Which categories are growing fastest? ---------------------------------
-- January–August 2018 against January–August 2017 (the data stops in August
-- 2018). Only categories with at least 50,000 BRL in January–August 2017 are ranked.
-- All categories together grew 141%.
WITH by_year AS (
    SELECT p.category,
           SUM(CASE WHEN f.purchase_month BETWEEN '2017-01' AND '2017-08' THEN i.price ELSE 0 END) AS rev_2017,
           SUM(CASE WHEN f.purchase_month BETWEEN '2018-01' AND '2018-08' THEN i.price ELSE 0 END) AS rev_2018
    FROM order_items i
    JOIN order_facts f ON f.order_id = i.order_id
    JOIN products p    ON p.product_id = i.product_id
    WHERE f.order_status = 'delivered'
    GROUP BY p.category
)
SELECT category,
       ROUND(rev_2017, 0)                                 AS rev_2017,
       ROUND(rev_2018, 0)                                 AS rev_2018,
       ROUND(rev_2018 - rev_2017, 0)                      AS change,
       ROUND(100.0 * (rev_2018 - rev_2017) / rev_2017, 0) AS growth_pct
FROM by_year
WHERE rev_2017 >= 50000
ORDER BY growth_pct DESC;
