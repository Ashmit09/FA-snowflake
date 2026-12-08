import pandas as pd, numpy as np, json, sys
from scipy.optimize import minimize
R="results/"
S=["BANKBARODA","HDFCLIFE","HINDALCO","ITC","WIPRO"]
ann=pd.read_csv(R+"f_annual.csv").set_index("TICKER")
cov=pd.read_csv(R+"f_cov.csv").pivot(index="STOCK_1",columns="STOCK_2",values="ANN_COV").loc[S,S]
mu=ann.loc[S,"ANN_RETURN"].values; C=cov.values; RF=0.066; CAP=0.35
rng=np.random.default_rng(42); W=[]
while len(W)<10000:
    w=rng.dirichlet(np.ones(5),size=20000); w=w[(w<=CAP).all(1)]
    W.extend(w[:10000-len(W)])
W=np.array(W); ret=W@mu; vol=np.sqrt(np.einsum("ij,jk,ik->i",W,C,W)); sh=(ret-RF)/vol
pd.DataFrame(np.c_[W,ret,vol,sh],columns=S+["RET","VOL","SHARPE"]).to_csv(R+"f_mc_portfolios.csv",index=False)
iv,isr=vol.argmin(),sh.argmax()
cons=[{"type":"eq","fun":lambda w:w.sum()-1}]; b=[(0,CAP)]*5; x0=np.ones(5)/5
mv=minimize(lambda w:w@C@w,x0,bounds=b,constraints=cons).x
ms=minimize(lambda w:-(w@mu-RF)/np.sqrt(w@C@w),x0,bounds=b,constraints=cons).x
def pk(w): r=w@mu; v=np.sqrt(w@C@w); return dict(weights=dict(zip(S,w.round(6))),ret=r,vol=v,sharpe=(r-RF)/v)
out=dict(mc_minvar=pk(W[iv]),mc_maxsharpe=pk(W[isr]),opt_minvar=pk(mv),opt_maxsharpe=pk(ms),
         eq_weight=pk(np.ones(5)/5), n=len(W))
json.dump(out,open(R+"f_portfolios.json","w"),indent=1,default=float)
print(json.dumps(out,indent=1,default=float))
