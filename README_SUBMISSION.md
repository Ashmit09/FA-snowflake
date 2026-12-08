# FA CCA (BCB701) - Roll No. 6 - Submission Pack

## What is in this folder
| File | Submit? | Purpose |
|---|---|---|
| `FA_CCA_Report_Roll06_DRAFT.pdf` | after the steps below | Full 19-page report, Parts A-H (compiled draft) |
| `Overleaf_Project/` | - | LaTeX source (main.tex + figures/ + screenshots/) - upload this folder to Overleaf |
| `FA_CCA_SETUP.sql` | YES | Snowflake worksheet - every query used in the report (Tasks A-G) |
| `all_prices.csv` | YES | Raw data, 7 instruments, 5,548 rows (Yahoo Finance, 1-Nov-2022 to 31-Oct-2025) |
| `FA_CCA_Snowflake_Roll06.ipynb` | YES | Colab notebook: download -> load to Snowflake -> pull results -> optimise -> charts |
| `results/` | optional | CSV output of every named SQL query + portfolio results |
| `figures/` | - | All 10 charts (PNG, 200 dpi) |
| `scripts/` | - | Helper scripts used to build the pack |

## Your assignment (R = 6)
Basket ITC, WIPRO, HINDALCO, HDFCLIFE, BANKBARODA | Crypto SOL-USD | Rf 6.6% | VaR 99%, h = 5 days |
cap 35% | PD 2%, Recovery 65% (LGD 35%), EAD Rs 5,00,000 | VaR position: Rs 10 lakh in HINDALCO.

## Steps before you submit (about 30-40 min)
1. Open `Overleaf_Project/main.tex` and name (Ashmit Sharma) and USN (1BY23CB006) are already filled in on lines 6-7.
2. Create the Snowflake free trial (signup.snowflake.com, Standard edition).
3. In Google Colab, upload `FA_CCA_Snowflake_Roll06.ipynb`, `FA_CCA_SETUP.sql`; run cells 1-3
   (fill in your account identifier and username in cell 3). Expect "rows: 5548".
4. In Snowsight, open a new SQL worksheet, paste `FA_CCA_SETUP.sql`, press **Run All**.
5. Take two screenshots (PNG) and put them in `Overleaf_Project/screenshots/` with these exact names:
   - `fig_snowsight_allprices.png` - ALL_PRICES table columns + result of query `a_rowcounts`
   - `fig_snowsight_returns.png` - result of query `b_returns_summary`
   Until they exist, the PDF shows small red "Insert Snowsight screenshot" boxes in their place.
6. Run notebook cells 5-8 to pull the results back from Snowflake and confirm they match the report
   (they should match exactly; tiny differences can appear if Yahoo revises its dividend adjustments).
7. Upload `Overleaf_Project/` to Overleaf (New Project -> Upload Project as a .zip), compile with pdfLaTeX, download the PDF.
8. Submit: report PDF + `FA_CCA_SETUP.sql` + `all_prices.csv` (+ the notebook).
