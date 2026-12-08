import yfinance as yf, pandas as pd
tickers = {"ITC.NS":"ITC","WIPRO.NS":"WIPRO","HINDALCO.NS":"HINDALCO",
           "HDFCLIFE.NS":"HDFCLIFE","BANKBARODA.NS":"BANKBARODA","^NSEI":"NSEI","SOL-USD":"SOL_USD"}
frames=[]
for tk,name in tickers.items():
    df = yf.download(tk, start="2022-11-01", end="2025-11-01", auto_adjust=True, progress=False)
    if isinstance(df.columns, pd.MultiIndex):
        df.columns = df.columns.get_level_values(0)
    df = df.reset_index()[["Date","Open","High","Low","Close","Volume"]]
    df.columns = ["trade_date","open","high","low","close","volume"]
    df.insert(0, "ticker", name)
    frames.append(df); print(name, len(df), "rows", df.trade_date.min().date(), df.trade_date.max().date())
pd.concat(frames, ignore_index=True).to_csv("all_prices.csv", index=False)
