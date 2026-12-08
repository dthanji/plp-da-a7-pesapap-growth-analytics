-- PesaPap growth analytics (SQLite). The notebook splits on "@query" markers and runs each block via pd.read_sql.
-- @query setup_view
-- Business question: which transactions are logically valid (not dated before the user's signup)?
CREATE VIEW IF NOT EXISTS valid_txn AS
SELECT t.txn_id, t.user_id, t.txn_date, t.product, t.amount
FROM transactions t JOIN users u ON u.user_id = t.user_id
WHERE t.txn_date >= u.signup_date;

-- @query validation
-- Business question: can we trust signup dates? How many transactions/users/GMV pre-date signup, plus orphans, duplicates, bad amounts?
SELECT COUNT(*) AS total_txns,
  SUM(t.txn_date < u.signup_date) AS txns_before_signup,
  ROUND(100.0 * SUM(t.txn_date < u.signup_date) / COUNT(*), 2) AS pct_txns_before_signup,
  COUNT(DISTINCT CASE WHEN t.txn_date < u.signup_date THEN t.user_id END) AS users_affected,
  SUM(CASE WHEN t.txn_date < u.signup_date THEN t.amount ELSE 0 END) AS gmv_before_signup_kes,
  ROUND(100.0 * SUM(CASE WHEN t.txn_date < u.signup_date THEN t.amount ELSE 0 END) / SUM(t.amount), 2) AS pct_gmv_before_signup,
  MAX(CASE WHEN t.txn_date < u.signup_date THEN julianday(u.signup_date) - julianday(t.txn_date) END) AS max_days_before_signup,
  SUM(u.user_id IS NULL) AS orphan_txns,
  (SELECT COUNT(*) - COUNT(DISTINCT txn_id) FROM transactions) AS duplicate_txn_ids,
  SUM(t.amount IS NULL OR t.amount <= 0) AS bad_amounts
FROM transactions t LEFT JOIN users u ON u.user_id = t.user_id;

-- @query q_a
-- Business question (a): how big is the business (users, active users, transactions, GMV, AOV)?
SELECT (SELECT COUNT(*) FROM users) AS total_users, COUNT(DISTINCT user_id) AS active_users,
  COUNT(*) AS transactions, SUM(amount) AS gmv_kes, ROUND(AVG(amount), 0) AS aov_kes
FROM valid_txn;

-- @query q_b
-- Business question (b): how many users sign up each month, by acquisition channel?
SELECT strftime('%Y-%m', signup_date) AS signup_month, COUNT(*) AS signups,
  SUM(acquisition_channel = 'Referral') AS referral, SUM(acquisition_channel = 'Social') AS social,
  SUM(acquisition_channel = 'Agent') AS agent, SUM(acquisition_channel = 'Search') AS search
FROM users GROUP BY 1 ORDER BY 1;

-- @query q_c
-- Business question (c): which products drive transactions and GMV (share, average ticket)?
SELECT product, COUNT(*) AS transactions, SUM(amount) AS gmv_kes, ROUND(AVG(amount), 0) AS avg_ticket_kes,
  ROUND(100.0 * SUM(amount) / SUM(SUM(amount)) OVER (), 1) AS pct_of_gmv
FROM valid_txn GROUP BY product ORDER BY gmv_kes DESC;

-- @query q_d
-- Business question (d): which counties have the most users and highest GMV per user?
SELECT u.county, COUNT(DISTINCT u.user_id) AS users, COUNT(DISTINCT v.user_id) AS active_users,
  COALESCE(SUM(v.amount), 0) AS gmv_kes,
  ROUND(COALESCE(SUM(v.amount), 0) * 1.0 / COUNT(DISTINCT u.user_id), 0) AS gmv_per_user_kes
FROM users u LEFT JOIN valid_txn v ON v.user_id = u.user_id
GROUP BY u.county ORDER BY gmv_kes DESC;

-- @query q_e
-- Business question (e): which acquisition channel gives the best activation and GMV per active user?
SELECT u.acquisition_channel, COUNT(DISTINCT u.user_id) AS users, COUNT(DISTINCT v.user_id) AS active_users,
  ROUND(100.0 * COUNT(DISTINCT v.user_id) / COUNT(DISTINCT u.user_id), 1) AS activation_pct,
  ROUND(SUM(v.amount) * 1.0 / COUNT(DISTINCT v.user_id), 0) AS gmv_per_active_user_kes
FROM users u LEFT JOIN valid_txn v ON v.user_id = u.user_id
GROUP BY u.acquisition_channel ORDER BY activation_pct DESC;

-- @query q_f
-- Business question (f): what share of each signup-month cohort transacts within 30 days of signup?
SELECT strftime('%Y-%m', u.signup_date) AS signup_month, COUNT(*) AS signups,
  SUM(a.user_id IS NOT NULL) AS activated_30d,
  ROUND(100.0 * SUM(a.user_id IS NOT NULL) / COUNT(*), 1) AS activation_30d_pct
FROM users u
LEFT JOIN (SELECT DISTINCT v.user_id FROM valid_txn v JOIN users x ON x.user_id = v.user_id
           WHERE julianday(v.txn_date) - julianday(x.signup_date) <= 30) a ON a.user_id = u.user_id
GROUP BY 1 ORDER BY 1;

-- @query q_g
-- Business question (g): how is GMV trending month over month (growth or decline)? Jan/Jun are partial months.
WITH monthly AS (
  SELECT strftime('%Y-%m', txn_date) AS month, COUNT(*) AS txns, SUM(amount) AS gmv_kes
  FROM valid_txn GROUP BY 1),
lagged AS (
  SELECT month, txns, gmv_kes, LAG(gmv_kes) OVER (ORDER BY month) AS prev_gmv_kes FROM monthly)
SELECT month, txns, gmv_kes, prev_gmv_kes,
  ROUND(100.0 * (gmv_kes - prev_gmv_kes) / prev_gmv_kes, 1) AS mom_growth_pct,
  CASE WHEN prev_gmv_kes IS NULL THEN 'n/a (first month)' WHEN gmv_kes > prev_gmv_kes THEN 'Growth'
       WHEN gmv_kes < prev_gmv_kes THEN 'Decline' ELSE 'Flat' END AS trend,
  CASE WHEN month IN ('2026-01', '2026-06') THEN 'partial month' ELSE 'full month' END AS coverage
FROM lagged ORDER BY month;

-- @query q_h
-- Business question (h): how quickly do users come back (gap between a user's consecutive transactions)?
WITH ordered AS (
  SELECT user_id, txn_date, LAG(txn_date) OVER (PARTITION BY user_id ORDER BY txn_date, txn_id) AS prev_date
  FROM valid_txn),
gaps AS (
  SELECT CASE WHEN prev_date IS NULL THEN NULL ELSE julianday(txn_date) - julianday(prev_date) END AS gap_days
  FROM ordered)
SELECT CASE WHEN gap_days IS NULL THEN '1. First transaction' WHEN gap_days <= 7 THEN '2. Within 7 days'
            WHEN gap_days <= 30 THEN '3. 8-30 days' ELSE '4. Over 30 days' END AS gap_bucket,
  COUNT(*) AS transactions, ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_transactions
FROM gaps GROUP BY 1 ORDER BY 1;
