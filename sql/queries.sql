-- PesaPap growth analytics: SQLite dialect.
-- The notebook splits this file on the "@query" markers and runs each block with pd.read_sql.
-- Tables: users(user_id PK), transactions(txn_id PK, user_id FK -> users), experiment(user_id PK/FK -> users).

-- @query setup_view
-- Business question: Which transactions are logically valid? (The validation query below shows that
-- a large share of transactions are dated BEFORE the user's signup date, so lifecycle metrics use this view.)
CREATE VIEW IF NOT EXISTS valid_txn AS
SELECT t.txn_id, t.user_id, t.txn_date, t.product, t.amount
FROM transactions AS t
JOIN users AS u ON u.user_id = t.user_id
WHERE t.txn_date >= u.signup_date;

-- @query validation
-- Business question: Can we trust the signup dates? How many transactions happen before the user signed up,
-- how many users and how much GMV are affected, and are there any other integrity problems (orphans, duplicates)?
SELECT
    COUNT(*)                                                              AS total_txns,
    SUM(CASE WHEN t.txn_date < u.signup_date THEN 1 ELSE 0 END)           AS txns_before_signup,
    ROUND(100.0 * SUM(CASE WHEN t.txn_date < u.signup_date THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_txns_before_signup,
    COUNT(DISTINCT CASE WHEN t.txn_date < u.signup_date THEN t.user_id END) AS users_affected,
    SUM(CASE WHEN t.txn_date < u.signup_date THEN t.amount ELSE 0 END)    AS gmv_before_signup_kes,
    ROUND(100.0 * SUM(CASE WHEN t.txn_date < u.signup_date THEN t.amount ELSE 0 END) / SUM(t.amount), 2) AS pct_gmv_before_signup,
    MAX(CASE WHEN t.txn_date < u.signup_date
             THEN julianday(u.signup_date) - julianday(t.txn_date) END)   AS max_days_before_signup,
    SUM(CASE WHEN u.user_id IS NULL THEN 1 ELSE 0 END)                    AS orphan_txns,
    (SELECT COUNT(*) - COUNT(DISTINCT txn_id) FROM transactions)          AS duplicate_txn_ids,
    (SELECT COUNT(*) - COUNT(DISTINCT user_id) FROM users)                AS duplicate_user_ids,
    SUM(CASE WHEN t.amount IS NULL OR t.amount <= 0 THEN 1 ELSE 0 END)    AS bad_amounts
FROM transactions AS t
LEFT JOIN users AS u ON u.user_id = t.user_id;

-- @query q_a
-- Business question (a): What is the overall size of the business: total users, active users,
-- transactions, GMV (KES) and average order value?
SELECT
    (SELECT COUNT(*) FROM users)   AS total_users,
    COUNT(DISTINCT v.user_id)      AS active_users,
    COUNT(*)                       AS transactions,
    SUM(v.amount)                  AS gmv_kes,
    ROUND(AVG(v.amount), 0)        AS aov_kes
FROM valid_txn AS v;

-- @query q_b
-- Business question (b): How many users signed up each month, and which acquisition channel brings the most?
SELECT
    strftime('%Y-%m', u.signup_date)                                  AS signup_month,
    COUNT(*)                                                          AS signups,
    SUM(CASE WHEN u.acquisition_channel = 'Referral' THEN 1 ELSE 0 END) AS referral,
    SUM(CASE WHEN u.acquisition_channel = 'Social'   THEN 1 ELSE 0 END) AS social,
    SUM(CASE WHEN u.acquisition_channel = 'Agent'    THEN 1 ELSE 0 END) AS agent,
    SUM(CASE WHEN u.acquisition_channel = 'Search'   THEN 1 ELSE 0 END) AS search
FROM users AS u
GROUP BY strftime('%Y-%m', u.signup_date)
ORDER BY signup_month;

-- @query q_c
-- Business question (c): Which products drive transactions and GMV, and what is each product's share and average ticket?
SELECT
    v.product,
    COUNT(*)                                                    AS transactions,
    SUM(v.amount)                                               AS gmv_kes,
    ROUND(AVG(v.amount), 0)                                     AS avg_ticket_kes,
    ROUND(100.0 * SUM(v.amount) / SUM(SUM(v.amount)) OVER (), 1) AS pct_of_gmv
FROM valid_txn AS v
GROUP BY v.product
ORDER BY gmv_kes DESC;

-- @query q_d
-- Business question (d): Which counties have the most users and the highest GMV per user?
SELECT
    u.county,
    COUNT(DISTINCT u.user_id)                          AS users,
    COUNT(DISTINCT v.user_id)                          AS active_users,
    COALESCE(SUM(v.amount), 0)                         AS gmv_kes,
    ROUND(COALESCE(SUM(v.amount), 0) * 1.0 / COUNT(DISTINCT u.user_id), 0) AS gmv_per_user_kes
FROM users AS u
LEFT JOIN valid_txn AS v ON v.user_id = u.user_id
GROUP BY u.county
ORDER BY gmv_kes DESC;

-- @query q_e
-- Business question (e): Which acquisition channel produces the most valuable users
-- (activation rate and GMV per active user)?
SELECT
    u.acquisition_channel,
    COUNT(DISTINCT u.user_id)                                            AS users,
    COUNT(DISTINCT v.user_id)                                            AS active_users,
    ROUND(100.0 * COUNT(DISTINCT v.user_id) / COUNT(DISTINCT u.user_id), 1) AS activation_pct,
    ROUND(SUM(v.amount) * 1.0 / COUNT(DISTINCT v.user_id), 0)            AS gmv_per_active_user_kes
FROM users AS u
LEFT JOIN valid_txn AS v ON v.user_id = u.user_id
GROUP BY u.acquisition_channel
ORDER BY activation_pct DESC;

-- @query q_f
-- Business question (f): What share of each signup-month cohort transacts within 30 days of signing up (30-day activation)?
SELECT
    strftime('%Y-%m', u.signup_date)                                   AS signup_month,
    COUNT(*)                                                           AS signups,
    SUM(CASE WHEN a.user_id IS NOT NULL THEN 1 ELSE 0 END)             AS activated_30d,
    ROUND(100.0 * SUM(CASE WHEN a.user_id IS NOT NULL THEN 1 ELSE 0 END) / COUNT(*), 1) AS activation_30d_pct
FROM users AS u
LEFT JOIN (
    SELECT DISTINCT v.user_id
    FROM valid_txn AS v
    JOIN users AS u2 ON u2.user_id = v.user_id
    WHERE julianday(v.txn_date) - julianday(u2.signup_date) <= 30
) AS a ON a.user_id = u.user_id
GROUP BY strftime('%Y-%m', u.signup_date)
ORDER BY signup_month;

-- @query q_g
-- Business question (g): How is GMV trending month over month, and in which months did it grow or decline?
-- (Jan 2026 data starts on the 15th and Jun 2026 ends on the 13th, so those months are flagged as partial.)
WITH monthly AS (
    SELECT strftime('%Y-%m', v.txn_date) AS month,
           COUNT(*)                      AS txns,
           SUM(v.amount)                 AS gmv_kes
    FROM valid_txn AS v
    GROUP BY strftime('%Y-%m', v.txn_date)
),
lagged AS (
    SELECT month, txns, gmv_kes,
           LAG(gmv_kes) OVER (ORDER BY month) AS prev_gmv_kes
    FROM monthly
)
SELECT
    month, txns, gmv_kes, prev_gmv_kes,
    ROUND(100.0 * (gmv_kes - prev_gmv_kes) / prev_gmv_kes, 1) AS mom_growth_pct,
    CASE WHEN prev_gmv_kes IS NULL      THEN 'n/a (first month)'
         WHEN gmv_kes > prev_gmv_kes    THEN 'Growth'
         WHEN gmv_kes < prev_gmv_kes    THEN 'Decline'
         ELSE 'Flat' END                                      AS trend,
    CASE WHEN month IN ('2026-01', '2026-06') THEN 'partial month' ELSE 'full month' END AS coverage
FROM lagged
ORDER BY month;

-- @query q_h
-- Business question (h): How quickly do users come back? Distribution of the gap between a user's
-- consecutive transactions (first transaction, within 7 days, 8-30 days, over 30 days).
WITH ordered AS (
    SELECT v.user_id, v.txn_date,
           LAG(v.txn_date) OVER (PARTITION BY v.user_id ORDER BY v.txn_date, v.txn_id) AS prev_date
    FROM valid_txn AS v
),
gaps AS (
    SELECT user_id,
           CASE WHEN prev_date IS NULL THEN NULL
                ELSE julianday(txn_date) - julianday(prev_date) END AS gap_days
    FROM ordered
)
SELECT
    CASE WHEN gap_days IS NULL THEN '1. First transaction'
         WHEN gap_days <= 7    THEN '2. Within 7 days'
         WHEN gap_days <= 30   THEN '3. 8-30 days'
         ELSE                       '4. Over 30 days' END AS gap_bucket,
    COUNT(*)                                               AS transactions,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)     AS pct_of_transactions
FROM gaps
GROUP BY 1
ORDER BY 1;
