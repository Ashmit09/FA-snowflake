/* =====================================================================
   FINANCIAL ANALYTICS (BCB701) - CCA : Analysing an Equity Portfolio in Snowflake
   Snowflake SQL Worksheet  -  Roll Number R = 6
   ---------------------------------------------------------------------
   Basket  : index_k = (6 + 13k) mod 67 -> {6, 19, 32, 45, 58}
             ITC, WIPRO, HINDALCO, HDFCLIFE, BANKBARODA
   Crypto  : 6 mod 4 = 2 -> SOL-USD          Benchmark : NIFTY 50 (^NSEI)
   Params  : Rf = 6.6% | VaR 99% (R even) | h = 5 days | cap = 35%
             PD = 2% | Recovery = 65% (LGD 35%) | EAD = INR 5,00,000
   Window  : 1 Nov 2022 - 31 Oct 2025 (daily)
   HOW TO RUN: Snowsight -> Worksheet -> paste -> "Run All" (Ctrl+Shift+Enter).
   Every "TASK" header below matches a Part (A-H) of the report.
   ===================================================================== */

-- [SF-ONLY-BEGIN]
/* ---------------- TASK A.1  Infrastructure (run once) ---------------- */
CREATE WAREHOUSE IF NOT EXISTS FA_WH
  WAREHOUSE_SIZE = 'XSMALL' AUTO_SUSPEND = 60 AUTO_RESUME = TRUE;
CREATE DATABASE IF NOT EXISTS FA_DB;
CREATE SCHEMA   IF NOT EXISTS FA_DB.MARKET;
USE WAREHOUSE FA_WH; USE DATABASE FA_DB; USE SCHEMA MARKET;

/* all_prices.csv is pushed from Colab with write_pandas() into
   FA_DB.MARKET.ALL_PRICES (see FA_CCA_Snowflake_Roll06.ipynb).
   Verify TRADE_DATE landed as DATE (not NUMBER):                      */
DESCRIBE TABLE FA_DB.MARKET.ALL_PRICES;

/* FALLBACK - only if DESCRIBE shows TRADE_DATE as NUMBER(38,0)
   (pandas nanosecond epochs). Uncomment, run, and continue:
CREATE OR REPLACE TABLE FA_DB.MARKET.ALL_PRICES AS
SELECT TICKER, TO_TIMESTAMP_NTZ(TRADE_DATE, 9)::DATE AS TRADE_DATE,
       OPEN, HIGH, LOW, CLOSE, VOLUME
FROM   FA_DB.MARKET.ALL_PRICES;
*/
-- [SF-ONLY-END]

/* ---------------- TASK A.2  Rows loaded per instrument -------------- */
-- @name: a_rowcounts
SELECT TICKER,
       COUNT(*)        AS TOTAL_ROWS,
       MIN(TRADE_DATE) AS FIRST_DATE,
       MAX(TRADE_DATE) AS LAST_DATE
FROM   FA_DB.MARKET.ALL_PRICES
GROUP  BY TICKER
ORDER  BY TICKER;

/* =====================================================================
   PART B - CLEANING & PREPARATION (Module 2)
   ===================================================================== */

/* ---------------- TASK B.1  Data-quality audit ---------------------- */
-- @name: b_missing
SELECT TICKER,
       COUNT(*)                                   AS N_ROWS,
       COUNT_IF(OPEN   IS NULL) + COUNT_IF(HIGH  IS NULL) + COUNT_IF(LOW IS NULL)
     + COUNT_IF(CLOSE  IS NULL) + COUNT_IF(VOLUME IS NULL)      AS MISSING_FIELDS,
       COUNT_IF(CLOSE <= 0 OR OPEN <= 0 OR HIGH < LOW OR VOLUME < 0) AS INVALID_ROWS,
       COUNT_IF(HIGH < GREATEST(OPEN, CLOSE) OR LOW > LEAST(OPEN, CLOSE)) AS OHLC_INCONSISTENT,
       COUNT_IF(VOLUME = 0)                       AS ZERO_VOLUME_ROWS
FROM   FA_DB.MARKET.ALL_PRICES
GROUP  BY TICKER
ORDER  BY TICKER;

-- @name: b_duplicates
SELECT TICKER, TRADE_DATE, COUNT(*) AS N
FROM   FA_DB.MARKET.ALL_PRICES
GROUP  BY TICKER, TRADE_DATE
HAVING COUNT(*) > 1;

-- @name: b_zero_volume
SELECT TICKER, TRADE_DATE, CLOSE, VOLUME
FROM   FA_DB.MARKET.ALL_PRICES
WHERE  VOLUME = 0
ORDER  BY TRADE_DATE, TICKER;

/* ---------------- TASK B.2  De-duplicate + align + forward-fill ----
   1. QUALIFY ROW_NUMBER() keeps exactly one row per (ticker, date).
   2. The master calendar = NSE trading dates (dates on which NIFTY 50 traded).
   3. Every instrument is cross-joined onto that calendar, so SOL-USD weekend /
      Indian-holiday rows drop out and any missing NSE day becomes a NULL.
   4. NULL closes are forward-filled with LAST_VALUE(...) IGNORE NULLS
      (prices only - never returns).                                      */
CREATE OR REPLACE TABLE FA_DB.MARKET.CLEAN_PRICES AS
WITH dedup AS (
    SELECT *
    FROM   FA_DB.MARKET.ALL_PRICES
    QUALIFY ROW_NUMBER() OVER (PARTITION BY TICKER, TRADE_DATE ORDER BY TRADE_DATE) = 1
),
cal  AS (SELECT DISTINCT TRADE_DATE FROM dedup WHERE TICKER = 'NSEI'),
tick AS (SELECT DISTINCT TICKER     FROM dedup),
grid AS (
    SELECT t.TICKER, c.TRADE_DATE, d.OPEN, d.HIGH, d.LOW, d.CLOSE AS RAW_CLOSE, d.VOLUME
    FROM   cal c CROSS JOIN tick t
    LEFT   JOIN dedup d ON d.TICKER = t.TICKER AND d.TRADE_DATE = c.TRADE_DATE
)
SELECT TICKER, TRADE_DATE, OPEN, HIGH, LOW, VOLUME, RAW_CLOSE,
       LAST_VALUE(RAW_CLOSE) IGNORE NULLS OVER (PARTITION BY TICKER ORDER BY TRADE_DATE
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)            AS CLOSE,
       IFF(RAW_CLOSE IS NULL, 1, 0)                                       AS WAS_FILLED
FROM   grid;

-- @name: b_clean_summary
SELECT TICKER,
       COUNT(*)            AS CLEAN_ROWS,
       SUM(WAS_FILLED)     AS GAPS_FORWARD_FILLED,
       COUNT_IF(CLOSE IS NULL) AS STILL_NULL
FROM   FA_DB.MARKET.CLEAN_PRICES
GROUP  BY TICKER
ORDER  BY TICKER;

-- @name: b_common_dates
SELECT COUNT(*) AS COMMON_DATES_ALL_7
FROM  (SELECT TRADE_DATE FROM FA_DB.MARKET.CLEAN_PRICES
       WHERE CLOSE IS NOT NULL
       GROUP BY TRADE_DATE HAVING COUNT(DISTINCT TICKER) = 7);

/* ---------------- TASK B.3  Daily log returns (LAG window) ---------- */
CREATE OR REPLACE VIEW FA_DB.MARKET.RETURNS AS
SELECT TICKER, TRADE_DATE, CLOSE,
       LN(CLOSE / LAG(CLOSE) OVER (PARTITION BY TICKER ORDER BY TRADE_DATE)) AS LOG_RET
FROM   FA_DB.MARKET.CLEAN_PRICES;

-- @name: b_returns_summary
SELECT TICKER,
       COUNT(*)               AS TOTAL_OBSERVATIONS,
       COUNT(LOG_RET)         AS VALID_RETURNS,
       COUNT_IF(LOG_RET IS NULL) AS NULL_RETURNS,
       AVG(LOG_RET)           AS AVG_LOG_RETURN,
       STDDEV(LOG_RET)        AS RETURN_VOLATILITY
FROM   FA_DB.MARKET.RETURNS
GROUP  BY TICKER
ORDER  BY TICKER;

/* =====================================================================
   PART C - DESCRIPTIVE & DISTRIBUTIONAL STATISTICS (Module 1)
   (Snowflake KURTOSIS = sample EXCESS kurtosis; normal = 0)
   ===================================================================== */
CREATE OR REPLACE VIEW FA_DB.MARKET.V_STATS AS
SELECT TICKER,
       COUNT(LOG_RET)    AS N,
       AVG(LOG_RET)      AS MEAN_RET,
       MEDIAN(LOG_RET)   AS MEDIAN_RET,
       STDDEV(LOG_RET)   AS VOLATILITY,
       SKEW(LOG_RET)     AS SKEWNESS,
       KURTOSIS(LOG_RET) AS EXCESS_KURT,
       MIN(LOG_RET)      AS WORST_DAY,
       MAX(LOG_RET)      AS BEST_DAY
FROM   FA_DB.MARKET.RETURNS
WHERE  LOG_RET IS NOT NULL
GROUP  BY TICKER;

-- @name: c_stats
SELECT * FROM FA_DB.MARKET.V_STATS ORDER BY TICKER;

/* =====================================================================
   PART D - EXPLORATORY ANALYSIS (Module 2)
   ===================================================================== */
CREATE OR REPLACE VIEW FA_DB.MARKET.V_CORR AS
SELECT a.TICKER AS STOCK_1, b.TICKER AS STOCK_2,
       CORR(a.LOG_RET, b.LOG_RET) AS CORRELATION
FROM   FA_DB.MARKET.RETURNS a
JOIN   FA_DB.MARKET.RETURNS b ON a.TRADE_DATE = b.TRADE_DATE
WHERE  a.TICKER NOT IN ('NSEI','SOL_USD') AND b.TICKER NOT IN ('NSEI','SOL_USD')
GROUP  BY a.TICKER, b.TICKER;

-- @name: d_corr
SELECT * FROM FA_DB.MARKET.V_CORR ORDER BY STOCK_1, STOCK_2;

-- @name: d_corr_pairs_ranked
SELECT STOCK_1, STOCK_2, CORRELATION
FROM   FA_DB.MARKET.V_CORR
WHERE  STOCK_1 < STOCK_2
ORDER  BY CORRELATION DESC;

-- Base-100 performance index
CREATE OR REPLACE VIEW FA_DB.MARKET.V_NORM100 AS
SELECT TICKER, TRADE_DATE,
       100 * CLOSE / FIRST_VALUE(CLOSE) OVER (PARTITION BY TICKER ORDER BY TRADE_DATE) AS IDX100
FROM   FA_DB.MARKET.CLEAN_PRICES;

-- @name: d_norm100_summary
SELECT TICKER,
       MAX_BY(IDX100, TRADE_DATE) AS FINAL_IDX,
       MAX(IDX100)                AS PEAK_IDX,
       MAX_BY(TRADE_DATE, IDX100) AS PEAK_DATE,
       MIN(IDX100)                AS TROUGH_IDX,
       MIN_BY(TRADE_DATE, IDX100) AS TROUGH_DATE
FROM   FA_DB.MARKET.V_NORM100
WHERE  TICKER NOT IN ('NSEI','SOL_USD')
GROUP  BY TICKER
ORDER  BY FINAL_IDX DESC;

-- Candlestick data: HINDALCO, October 2025, with 5-/10-day moving averages
-- (MAs computed on the full series first so the first October days are not truncated)
-- @name: d_candle
WITH s AS (
    SELECT TICKER, TRADE_DATE, OPEN, HIGH, LOW, CLOSE, VOLUME,
           AVG(CLOSE) OVER (PARTITION BY TICKER ORDER BY TRADE_DATE
                            ROWS BETWEEN 4 PRECEDING AND CURRENT ROW) AS MA5,
           AVG(CLOSE) OVER (PARTITION BY TICKER ORDER BY TRADE_DATE
                            ROWS BETWEEN 9 PRECEDING AND CURRENT ROW) AS MA10
    FROM   FA_DB.MARKET.CLEAN_PRICES
    WHERE  TICKER = 'HINDALCO'
)
SELECT * FROM s
WHERE  TRADE_DATE BETWEEN '2025-10-01' AND '2025-10-31'
ORDER  BY TRADE_DATE;

/* =====================================================================
   PART E - RISK ANALYTICS (Module 3)
   R = 6 -> 99% confidence (alpha = 0.01, Z = 2.326348), h = 5 days,
   notional = INR 10,00,000
   ===================================================================== */
CREATE OR REPLACE VIEW FA_DB.MARKET.V_VAR AS
SELECT TICKER,
       -PERCENTILE_CONT(0.01) WITHIN GROUP (ORDER BY LOG_RET)                        AS HIST_VAR_PCT,
       -PERCENTILE_CONT(0.01) WITHIN GROUP (ORDER BY LOG_RET) * 1000000               AS HIST_VAR_1D_INR,
       -PERCENTILE_CONT(0.01) WITHIN GROUP (ORDER BY LOG_RET) * 1000000 * SQRT(5)     AS HIST_VAR_5D_INR,
       (2.326348 * STDDEV(LOG_RET) - AVG(LOG_RET)) * 1000000                          AS PARAM_VAR_1D_INR,
       (2.326348 * STDDEV(LOG_RET) - AVG(LOG_RET)) * 1000000 * SQRT(5)                AS PARAM_VAR_5D_INR
FROM   FA_DB.MARKET.RETURNS
WHERE  LOG_RET IS NOT NULL AND TICKER NOT IN ('NSEI','SOL_USD')
GROUP  BY TICKER;

-- @name: e_var
SELECT v.*,
       HIST_VAR_1D_INR - PARAM_VAR_1D_INR                          AS GAP_1D_INR,
       100 * (HIST_VAR_1D_INR - PARAM_VAR_1D_INR) / PARAM_VAR_1D_INR AS GAP_1D_PCT
FROM   FA_DB.MARKET.V_VAR v
ORDER  BY HIST_VAR_1D_INR DESC;

-- Expected Shortfall (CVaR) at 99% - average loss beyond the VaR cut-off (extension)
-- @name: e_es
WITH q AS (SELECT TICKER, PERCENTILE_CONT(0.01) WITHIN GROUP (ORDER BY LOG_RET) AS P01
           FROM FA_DB.MARKET.RETURNS WHERE LOG_RET IS NOT NULL GROUP BY TICKER)
SELECT r.TICKER, COUNT(*) AS TAIL_DAYS, -AVG(r.LOG_RET) * 1000000 AS ES_1D_INR
FROM   FA_DB.MARKET.RETURNS r JOIN q ON r.TICKER = q.TICKER
WHERE  r.LOG_RET <= q.P01 AND r.TICKER NOT IN ('NSEI','SOL_USD')
GROUP  BY r.TICKER
ORDER  BY r.TICKER;

-- Credit-risk Expected Loss: EL = PD x LGD x EAD  (baseline vs 3x PD stress)
-- @name: e_credit
SELECT 'Baseline' AS SCENARIO, 0.02 AS PD, 0.65 AS RECOVERY, 0.35 AS LGD, 500000 AS EAD,
       0.02 * 0.35 * 500000 AS EXPECTED_LOSS
UNION ALL
SELECT 'Stressed (3 x PD)', 0.06, 0.65, 0.35, 500000, 0.06 * 0.35 * 500000;

/* =====================================================================
   PART F - PORTFOLIO ANALYTICS (Module 4)
   ===================================================================== */
-- Annualised return / volatility (252-day convention)
-- @name: f_annual
SELECT TICKER,
       252 * AVG(LOG_RET)             AS ANN_RETURN,
       SQRT(252) * STDDEV(LOG_RET)    AS ANN_VOL
FROM   FA_DB.MARKET.RETURNS
WHERE  LOG_RET IS NOT NULL
GROUP  BY TICKER
ORDER  BY TICKER;

-- Annualised covariance matrix (input to Markowitz optimisation)
CREATE OR REPLACE VIEW FA_DB.MARKET.V_COV AS
SELECT a.TICKER AS STOCK_1, b.TICKER AS STOCK_2,
       252 * COVAR_SAMP(a.LOG_RET, b.LOG_RET) AS ANN_COV
FROM   FA_DB.MARKET.RETURNS a
JOIN   FA_DB.MARKET.RETURNS b ON a.TRADE_DATE = b.TRADE_DATE
WHERE  a.TICKER NOT IN ('NSEI','SOL_USD') AND b.TICKER NOT IN ('NSEI','SOL_USD')
GROUP  BY a.TICKER, b.TICKER;

-- @name: f_cov
SELECT * FROM FA_DB.MARKET.V_COV ORDER BY STOCK_1, STOCK_2;

-- Beta vs NIFTY 50 (REGR_SLOPE) + correlation with the index
CREATE OR REPLACE VIEW FA_DB.MARKET.V_BETA AS
SELECT s.TICKER,
       REGR_SLOPE(s.LOG_RET, m.LOG_RET) AS BETA,
       CORR(s.LOG_RET, m.LOG_RET)       AS CORR_NIFTY,
       REGR_R2(s.LOG_RET, m.LOG_RET)    AS R_SQUARED
FROM   FA_DB.MARKET.RETURNS s
JOIN   FA_DB.MARKET.RETURNS m ON s.TRADE_DATE = m.TRADE_DATE AND m.TICKER = 'NSEI'
WHERE  s.TICKER <> 'NSEI'
GROUP  BY s.TICKER;

-- @name: f_beta
SELECT * FROM FA_DB.MARKET.V_BETA ORDER BY BETA DESC;

-- 30-day rolling annualised volatility (BANKBARODA), complete 30-day windows only
CREATE OR REPLACE VIEW FA_DB.MARKET.V_ROLLVOL AS
SELECT TICKER, TRADE_DATE,
       SQRT(252) * STDDEV(LOG_RET) OVER (PARTITION BY TICKER ORDER BY TRADE_DATE
                   ROWS BETWEEN 29 PRECEDING AND CURRENT ROW)  AS ROLL_VOL_30,
       COUNT(LOG_RET) OVER (PARTITION BY TICKER ORDER BY TRADE_DATE
                   ROWS BETWEEN 29 PRECEDING AND CURRENT ROW)  AS N_IN_WINDOW
FROM   FA_DB.MARKET.RETURNS
WHERE  LOG_RET IS NOT NULL;

-- @name: f_rollvol
SELECT TRADE_DATE, ROLL_VOL_30
FROM   FA_DB.MARKET.V_ROLLVOL
WHERE  TICKER = 'BANKBARODA' AND N_IN_WINDOW = 30
ORDER  BY TRADE_DATE;

-- @name: f_rollvol_summary
SELECT COUNT(*)                         AS WINDOWS,
       MIN(TRADE_DATE)                  AS FIRST_WINDOW_END,
       MAX(ROLL_VOL_30)                 AS PEAK_VOL,
       MAX_BY(TRADE_DATE, ROLL_VOL_30)  AS PEAK_DATE,
       MIN(ROLL_VOL_30)                 AS LOW_VOL,
       MIN_BY(TRADE_DATE, ROLL_VOL_30)  AS LOW_DATE,
       AVG(ROLL_VOL_30)                 AS MEAN_VOL,
       MAX_BY(ROLL_VOL_30, TRADE_DATE)  AS LAST_VOL
FROM   FA_DB.MARKET.V_ROLLVOL
WHERE  TICKER = 'BANKBARODA' AND N_IN_WINDOW = 30;

/* =====================================================================
   PART G - ADVANCED APPLICATION (Module 5)
   ===================================================================== */
-- 3-sigma anomaly (z-score) days
CREATE OR REPLACE VIEW FA_DB.MARKET.V_ANOMALY_DAYS AS
WITH st AS (
    SELECT TICKER, AVG(LOG_RET) AS M, STDDEV(LOG_RET) AS S
    FROM   FA_DB.MARKET.RETURNS WHERE LOG_RET IS NOT NULL GROUP BY TICKER
)
SELECT r.TICKER, r.TRADE_DATE, r.LOG_RET,
       (r.LOG_RET - x.M) / x.S AS Z_SCORE,
       IFF(r.LOG_RET > x.M, 'Positive', 'Negative') AS DIRECTION
FROM   FA_DB.MARKET.RETURNS r JOIN st x ON r.TICKER = x.TICKER
WHERE  ABS(r.LOG_RET - x.M) > 3 * x.S;

-- @name: g_anomaly_counts
SELECT TICKER,
       COUNT(*)                         AS TOTAL,
       COUNT_IF(DIRECTION = 'Positive') AS POS,
       COUNT_IF(DIRECTION = 'Negative') AS NEG
FROM   FA_DB.MARKET.V_ANOMALY_DAYS
GROUP  BY TICKER
ORDER  BY TOTAL DESC;

-- @name: g_anomaly_days
SELECT * FROM FA_DB.MARKET.V_ANOMALY_DAYS
WHERE  TICKER NOT IN ('NSEI','SOL_USD')
ORDER  BY ABS(Z_SCORE) DESC;

-- Crypto vs equities (aligned NSE calendar)
-- @name: g_crypto
SELECT TICKER,
       252 * AVG(LOG_RET)          AS ANN_RETURN,
       SQRT(252) * STDDEV(LOG_RET) AS ANN_VOL,
       SKEW(LOG_RET)               AS SKEWNESS,
       KURTOSIS(LOG_RET)           AS EXCESS_KURT
FROM   FA_DB.MARKET.RETURNS
WHERE  LOG_RET IS NOT NULL AND TICKER <> 'NSEI'
GROUP  BY TICKER
ORDER  BY ANN_VOL DESC;

-- SOL-USD on its own 24/7 calendar (365-day annualisation) - robustness check
-- @name: g_crypto_247
WITH s AS (
    SELECT TRADE_DATE,
           LN(CLOSE / LAG(CLOSE) OVER (ORDER BY TRADE_DATE)) AS LOG_RET
    FROM   FA_DB.MARKET.ALL_PRICES WHERE TICKER = 'SOL_USD'
)
SELECT COUNT(LOG_RET)              AS N,
       365 * AVG(LOG_RET)          AS ANN_RETURN,
       SQRT(365) * STDDEV(LOG_RET) AS ANN_VOL,
       SKEW(LOG_RET)               AS SKEWNESS,
       KURTOSIS(LOG_RET)           AS EXCESS_KURT
FROM   s;

/* ---------------- End of worksheet ---------------------------------- */
