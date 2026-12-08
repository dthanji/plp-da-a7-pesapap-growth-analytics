# PesaPap Growth Analytics (PLP DA Assignment 7)

## Project summary
PesaPap is a Kenyan digital-payments start-up. The growth team needs (1) a KPI scorecard, (2) SQL answers to specific business questions, and (3) a recommendation on whether to roll out a **simplified sign-up screen** (experiment group B). Data is synthetic and produced by `generate_data.py` (seed 77).

**Headline recommendation:** roll out the simplified screen. Conversion rose from 10.46% (A) to 13.81% (B), a +3.34 pp / +32% relative lift (chi-square p = 0.0052; 95% CI +1.0 to +5.7 pp). Ramp in stages, audit the borderline 50/50 split (p = 0.037) and watch downstream retention. See `reports/growth_memo.md`.

**Key data finding:** 31.1% of transactions (3,737 of 12,000; 1,749 users) are dated *before* the user's signup date. They are excluded from KPIs, RFM and cohorts through the `valid_txn` view; the raw tables are untouched.

## Tables
| Table | Columns | Primary key | Foreign key |
|---|---|---|---|
| `users` (3,000 rows) | user_id, signup_date, county, acquisition_channel | `user_id` | none |
| `transactions` (12,000 rows) | txn_id, user_id, txn_date, product, amount (KES) | `txn_id` | `user_id` -> `users.user_id` |
| `experiment` (3,000 rows) | user_id, group (A/B), converted (0/1) | `user_id` | `user_id` -> `users.user_id` |
| `valid_txn` (view) | transactions with `txn_date >= signup_date` | `txn_id` | `user_id` -> `users.user_id` |

## Repository layout
```
README.md   generate_data.py   requirements.txt   .gitignore   pesapap_analysis.ipynb
sql/queries.sql          validation query + questions a-h (g and h use CTE, CASE WHEN, LAG)
reports/growth_memo.md   one-page memo (Result, Impact, Recommendation, Caveats)
```

## How to run
```bash
pip install -r requirements.txt
python generate_data.py          # creates users.csv, transactions.csv, experiment.csv (git-ignored)
jupyter nbconvert --to notebook --execute --inplace pesapap_analysis.ipynb
```
The notebook regenerates the CSVs if missing, builds `pesapap.db` (SQLite, git-ignored), runs every query in `sql/queries.sql` through `pd.read_sql`, then produces, in this order: validation, KPI scorecard with metric dictionary, RFM segment counts, cohort retention table (incomplete cells flagged `*`), the experiment analysis (H0/H1, balance check, chi-square, relative lift, 95% CI), and finally every SQL answer a-h.

## Git hygiene
`.gitignore` (repo root) excludes generated files: `*.db`, `users.csv`, `transactions.csv`, `experiment.csv`, `.ipynb_checkpoints/`, `__pycache__/`.

## Notes on the SQL
`sql/queries.sql` holds the validation query and questions a-h, each preceded by its business question. Questions **g** (month-over-month GMV) and **h** (repeat-transaction gaps) both use a CTE, `CASE WHEN` and `LAG`.
