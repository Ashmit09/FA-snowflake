"""Execute FA_CCA_SETUP.sql locally on DuckDB (Snowflake-dialect shim) and save each @name query to results/<name>.csv"""
import re, sys, duckdb, pandas as pd, pathlib
root = pathlib.Path(sys.argv[1]); sql = (root/"FA_CCA_SETUP.sql").read_text()
sql = re.sub(r"-- \[SF-ONLY-BEGIN\].*?-- \[SF-ONLY-END\]", "", sql, flags=re.S)
sql = re.sub(r"/\*.*?\*/", "", sql, flags=re.S)
tr = [(r"FA_DB\.MARKET\.", ""), (r"\bSKEW\(", "SKEWNESS("), (r"\bIFF\(", "IF("),
      (r"LAST_VALUE\((\w+)\) IGNORE NULLS OVER", r"LAST_VALUE(\1 IGNORE NULLS) OVER")]
for a, b in tr: sql = re.sub(a, b, sql)
con = duckdb.connect()
con.execute(f"""CREATE TABLE ALL_PRICES AS SELECT ticker AS TICKER, CAST(trade_date AS DATE) AS TRADE_DATE,
  open AS OPEN, high AS HIGH, low AS LOW, close AS CLOSE, CAST(volume AS BIGINT) AS VOLUME
  FROM read_csv_auto('{root/'all_prices.csv'}')""")
out = root/"results"
for stmt in [s.strip() for s in sql.split(";\n") if s.strip()]:
    m = re.search(r"-- @name: (\w+)", stmt)
    body = "\n".join(l for l in stmt.splitlines() if not l.strip().startswith("--")).strip().rstrip(";")
    if not body: continue
    if m:
        df = con.execute(body).df(); df.to_csv(out/f"{m.group(1)}.csv", index=False)
        print(f"[{m.group(1)}] {len(df)} rows")
    else:
        con.execute(body)
