import pandas as pd, numpy as np, json, matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt, matplotlib.dates as mdates
from matplotlib.patches import Rectangle
R="results/"; F="figures/"
S=["ITC","WIPRO","HINDALCO","HDFCLIFE","BANKBARODA"]
COL={"ITC":"#257de0","WIPRO":"#f47230","HINDALCO":"#00b894","HDFCLIFE":"#f2a600","BANKBARODA":"#ee7fac","SOL_USD":"#6a4ce2"}
TXT="#191919"; SUB="#666666"; GRID="#e6e6e6"
plt.rcParams.update({"font.family":"DejaVu Sans","font.size":9,"axes.edgecolor":"#bbbbbb","axes.labelcolor":TXT,
  "xtick.color":SUB,"ytick.color":SUB,"axes.grid":True,"grid.color":GRID,"grid.linewidth":0.6,
  "axes.axisbelow":True,"axes.spines.top":False,"axes.spines.right":False,"axes.titleweight":"bold","axes.titlesize":11,"savefig.dpi":200,"savefig.bbox":"tight"})
d=pd.read_csv("all_prices.csv",parse_dates=["trade_date"])
nse=sorted(d[d.ticker=="NSEI"].trade_date.unique())
P=d.pivot(index="trade_date",columns="ticker",values="close").loc[nse]
ret=np.log(P/P.shift()).iloc[1:]

# 1 Base-100
fig,ax=plt.subplots(figsize=(10,4.6)); N=100*P[S]/P[S].iloc[0]
for s in S:
    ax.plot(N.index,N[s],lw=1.4,color=COL[s],label=s)
    pass
ys=sorted([(N[s].iloc[-1],s) for s in S]); lab=[]
for v,s in ys:
    y=v if not lab or v-lab[-1]>7 else lab[-1]+7; lab.append(y)
    ax.annotate(f"{s} {v:.1f}",(N.index[-1],v),xytext=(N.index[-1]+pd.Timedelta(days=12),y),va="center",fontsize=8,color=TXT,arrowprops=dict(arrowstyle="-",color="#bbbbbb",lw=0.6))
ax.axhline(100,color=SUB,ls="--",lw=0.8); ax.set_title("Normalised Price Performance (Base = 100 on 1 Nov 2022)")
ax.set_ylabel("Index level (base 100)"); ax.set_xlabel("Trading date"); ax.legend(ncol=5,loc="upper left",frameon=False,fontsize=8)
ax.set_xlim(N.index[0],N.index[-1]+pd.Timedelta(days=150)); fig.savefig(F+"fig_norm100.png"); plt.close()

# 2 Correlation heatmap (sequential single hue)
c=pd.read_csv(R+"d_corr.csv").pivot(index="STOCK_1",columns="STOCK_2",values="CORRELATION").loc[S,S]
fig,ax=plt.subplots(figsize=(5.6,4.6)); im=ax.imshow(c.values,cmap="Blues",vmin=0,vmax=1); ax.grid(False)
ax.set_xticks(range(5),S,rotation=30,ha="right"); ax.set_yticks(range(5),S)
for i in range(5):
    for j in range(5):
        v=c.values[i,j]; ax.text(j,i,f"{v:.3f}",ha="center",va="center",fontsize=8.5,color="white" if v>0.6 else TXT)
cb=fig.colorbar(im,ax=ax,shrink=0.85); cb.set_label("Pearson correlation of daily log returns")
ax.set_title("5×5 Daily Return Correlation (n = 741)"); fig.savefig(F+"fig_corr_heatmap.png"); plt.close()

# 3 Candlestick HINDALCO Oct 2025
k=pd.read_csv(R+"d_candle.csv",parse_dates=["TRADE_DATE"]); x=np.arange(len(k))
fig,(a1,a2)=plt.subplots(2,1,figsize=(10,5.6),sharex=True,gridspec_kw={"height_ratios":[3,1]})
up,dn="#008a17","#ec4647"
for i,r in k.iterrows():
    col=up if r.CLOSE>=r.OPEN else dn
    a1.vlines(i,r.LOW,r.HIGH,color=col,lw=1)
    a1.add_patch(Rectangle((i-0.32,min(r.OPEN,r.CLOSE)),0.64,max(abs(r.CLOSE-r.OPEN),0.3),color=col))
    a2.bar(i,r.VOLUME/1e6,color=col,width=0.64,alpha=0.85)
a1.plot(x,k.MA5,color="#257de0",lw=1.6,label="5-day SMA"); a1.plot(x,k.MA10,color="#6a4ce2",lw=1.6,ls="--",label="10-day SMA")
a1.plot([],[],color=up,lw=6,label="Bullish (Close ≥ Open)"); a1.plot([],[],color=dn,lw=6,label="Bearish (Close < Open)")
a1.legend(ncol=4,frameon=False,fontsize=8,loc="upper left"); a1.set_ylabel("Price (INR)")
a1.set_title("HINDALCO — Daily Candlestick, October 2025 (21 NSE sessions) with 5/10-day SMA")
a2.set_ylabel("Volume (mn)"); a2.set_xticks(x,[t.strftime("%d %b") for t in k.TRADE_DATE],rotation=45,fontsize=7.5)
a1.set_ylim(k.LOW.min()*0.985,k.HIGH.max()*1.03); fig.savefig(F+"fig_candlestick.png"); plt.close()

# 4 VaR comparison
v=pd.read_csv(R+"e_var.csv").set_index("TICKER").loc[["HINDALCO","BANKBARODA","WIPRO","HDFCLIFE","ITC"]]
fig,axs=plt.subplots(1,2,figsize=(11,4.2))
for ax,(h,p,t) in zip(axs,[("HIST_VAR_1D_INR","PARAM_VAR_1D_INR","1-day 99% VaR"),("HIST_VAR_5D_INR","PARAM_VAR_5D_INR","5-day 99% VaR (√5 scaling)")]):
    xx=np.arange(5)
    b1=ax.bar(xx-0.2,v[h]/1e3,0.38,zorder=2,color="#257de0",label="Historical simulation (1st pct.)")
    b2=ax.bar(xx+0.2,v[p]/1e3,0.38,zorder=2,color="#f47230",label="Parametric normal (Z = 2.3263)")
    for b in list(b1)+list(b2): ax.text(b.get_x()+b.get_width()/2,b.get_height()+0.8,f"{b.get_height():.1f}k",ha="center",fontsize=6.5,color=TXT)
    ax.axvspan(-0.5,0.5,color="#f2a600",alpha=0.12,zorder=0)
    ax.set_xticks(xx,[s+("*" if s=="HINDALCO" else "") for s in v.index],rotation=20,fontsize=8); ax.set_ylabel("VaR (INR thousand)"); ax.set_title(t)
axs[0].legend(frameon=False,fontsize=8,loc="upper right")
fig.suptitle("99% Value at Risk on an INR 10,00,000 position — *HINDALCO = highest-weight stock (Max-Sharpe)",fontsize=10,y=1.02)
fig.savefig(F+"fig_var.png"); plt.close()

# 5 Efficient frontier
mc=pd.read_csv(R+"f_mc_portfolios.csv"); pj=json.load(open(R+"f_portfolios.json"))
fig,ax=plt.subplots(figsize=(9,5.2))
sc=ax.scatter(mc.VOL*100,mc.RET*100,c=mc.SHARPE,cmap="viridis",s=5,alpha=0.75)
cb=fig.colorbar(sc,ax=ax); cb.set_label("Sharpe ratio (Rf = 6.6%)")
a=pd.read_csv(R+"f_annual.csv").set_index("TICKER")
for s in S: ax.scatter(a.loc[s,"ANN_VOL"]*100,a.loc[s,"ANN_RETURN"]*100,marker="D",s=40,color=COL[s],edgecolor="white",zorder=4); ax.annotate(s,(a.loc[s,"ANN_VOL"]*100,a.loc[s,"ANN_RETURN"]*100),xytext={"HINDALCO":(-8,6),"BANKBARODA":(-6,-14)}.get(s,(5,-3)),ha="right" if s in("HINDALCO","BANKBARODA") else "left",textcoords="offset points",fontsize=8)
for key,lab,m,cl in [("mc_minvar","Minimum variance","*","#ec4647"),("mc_maxsharpe","Maximum Sharpe","*","#f47230")]:
    ax.scatter(pj[key]["vol"]*100,pj[key]["ret"]*100,marker=m,s=260,color=cl,edgecolor="white",zorder=5,label=f"{lab} ({pj[key]['ret']*100:.2f}%, {pj[key]['vol']*100:.2f}%)")
xs=np.linspace(0,26,10); ax.plot(xs,6.6+pj["mc_maxsharpe"]["sharpe"]*xs,color=SUB,ls=":",lw=1,label="Capital market line from Rf = 6.6%")
ax.set_xlim(12,35.5); ax.set_ylim(5,27)
ax.set_xlabel("Annualised volatility (%)"); ax.set_ylabel("Annualised expected return (%)")
ax.set_title("Simulated Efficient Frontier — 10,000 long-only portfolios, weight cap ≤ 35%"); ax.legend(frameon=True,facecolor="white",edgecolor="#dddddd",fontsize=8,loc="center right",bbox_to_anchor=(1.0,0.55))
fig.savefig(F+"fig_frontier.png"); plt.close()

# 6 Beta
b=pd.read_csv(R+"f_beta.csv"); b=b[b.TICKER!="SOL_USD"]
fig,ax=plt.subplots(figsize=(9,4)); bars=ax.bar(b.TICKER,b.BETA,color=[COL[t] for t in b.TICKER],width=0.6)
for bb,(be,co) in zip(bars,zip(b.BETA,b.CORR_NIFTY)): ax.text(bb.get_x()+bb.get_width()/2,be+0.03,f"β = {be:.3f}\n(ρ = {co:.3f})",ha="center",fontsize=8)
ax.axhline(1,color=TXT,ls="--",lw=0.9,label="Market (β = 1)"); ax.set_ylim(0,1.75); ax.legend(frameon=False)
ax.set_ylabel("Beta vs NIFTY 50"); ax.set_title("Systematic Risk — Beta vs NIFTY 50 (REGR_SLOPE, 741 days)"); fig.savefig(F+"fig_beta.png"); plt.close()

# 7 Rolling vol
rv=pd.read_csv(R+"f_rollvol.csv",parse_dates=["TRADE_DATE"])
fig,ax=plt.subplots(figsize=(10,3.9)); ax.plot(rv.TRADE_DATE,rv.ROLL_VOL_30*100,color="#ee7fac",lw=1.5,label="BANKBARODA 30-day rolling vol")
ax.axhline(rv.ROLL_VOL_30.mean()*100,color=SUB,ls="--",lw=0.9,label=f"Full-period mean {rv.ROLL_VOL_30.mean()*100:.2f}%")
pk=rv.loc[rv.ROLL_VOL_30.idxmax()]; ax.annotate(f"Peak {pk.ROLL_VOL_30*100:.2f}%\n{pk.TRADE_DATE:%d %b %Y}",(pk.TRADE_DATE,pk.ROLL_VOL_30*100),xytext=(30,-10),textcoords="offset points",fontsize=8,arrowprops=dict(arrowstyle="->",color=SUB))
ax.set_ylabel("Annualised volatility (%)"); ax.set_xlabel("Trading date"); ax.legend(frameon=False,fontsize=8,loc="upper left")
ax.set_title("BANKBARODA — 30-Day Rolling Annualised Volatility (712 complete windows)"); fig.savefig(F+"fig_rollvol.png"); plt.close()

# 8 Crypto vs equities
g=pd.read_csv(R+"g_crypto.csv")
fig,axs=plt.subplots(1,2,figsize=(11,4))
for ax,col,t,fmt in [(axs[0],"ANN_VOL","Annualised volatility (%)",lambda v:f"{v*100:.1f}%"),(axs[1],"EXCESS_KURT","Excess kurtosis (normal = 0)",lambda v:f"{v:.2f}")]:
    vals=g[col]*(100 if col=="ANN_VOL" else 1); bars=ax.bar(g.TICKER,vals,color=[COL[x] for x in g.TICKER],width=0.6)
    for bb,raw in zip(bars,g[col]): ax.text(bb.get_x()+bb.get_width()/2,bb.get_height()*1.01+0.2,fmt(raw),ha="center",fontsize=8)
    ax.set_title(t); ax.tick_params(axis="x",rotation=25)
fig.suptitle("Solana (SOL-USD) vs Assigned Indian Equities — Risk & Tail Heaviness (741 aligned days)",fontsize=10.5,fontweight="bold",y=1.02)
fig.savefig(F+"fig_crypto.png"); plt.close()

# 9 Return distributions vs normal
fig,axs=plt.subplots(1,5,figsize=(13,2.9),sharey=False)
st=pd.read_csv(R+"c_stats.csv").set_index("TICKER")
for ax,s in zip(axs,S):
    r=ret[s]*100; ax.hist(r,bins=60,density=True,color=COL[s],alpha=0.8)
    xx=np.linspace(r.min(),r.max(),300); m,sd=r.mean(),r.std()
    ax.plot(xx,np.exp(-0.5*((xx-m)/sd)**2)/(sd*np.sqrt(2*np.pi)),color=TXT,lw=1)
    ax.set_title(f"{s}\nκ = {st.loc[s,'EXCESS_KURT']:.2f}, skew = {st.loc[s,'SKEWNESS']:.2f}",fontsize=8.5); ax.set_xlabel("Daily log return (%)",fontsize=8)
axs[0].set_ylabel("Density")
fig.suptitle("Empirical return distributions (bars) vs fitted normal (black line)",fontsize=10.5,fontweight="bold",y=1.07)
fig.savefig(F+"fig_distributions.png"); plt.close()

# 10 Anomaly timeline
an=pd.read_csv(R+"g_anomaly_days.csv",parse_dates=["TRADE_DATE"])
fig,ax=plt.subplots(figsize=(10,3.6))
for i,s in enumerate(S):
    q=an[an.TICKER==s]; ax.scatter(q.TRADE_DATE,q.Z_SCORE,s=36,color=COL[s],edgecolor="white",linewidth=0.8,label=f"{s} ({len(q)})",zorder=3)
for y in (3,-3): ax.axhline(y,color=SUB,ls="--",lw=0.8)
ax.axhline(0,color="#bbbbbb",lw=0.6); ax.set_ylabel("Z-score"); ax.legend(ncol=5,frameon=False,fontsize=8,loc="upper center",bbox_to_anchor=(0.5,-0.08))
for dt,lab in [("2024-06-04","Election result\n4 Jun 2024"),("2023-02-01","Union Budget\n1 Feb 2023"),("2024-02-13","Novelis capex\n13 Feb 2024")]:
    q=an[an.TRADE_DATE==dt].Z_SCORE.min(); ax.annotate(lab,(pd.Timestamp(dt),q),xytext=(8,4),textcoords="offset points",fontsize=7.5,color=TXT)
ax.set_ylim(-10.5,7); ax.set_title("3-Sigma Anomaly Days Flagged in SQL (|Z| > 3) — 47 stock-days"); fig.savefig(F+"fig_anomalies.png"); plt.close()
print("figures done")
