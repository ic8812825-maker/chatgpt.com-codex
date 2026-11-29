"""Exact two-leg close-only reversal with ordered cash funding."""
from fractions import Fraction as F
from .r9_ledger import exact

def frontier(b,s,b_loss,s_profit,u,credit,*,d=300,v=1,c=2,tick=1):
    exact(b,s,b_loss,s_profit,u,credit,d,v,c,tick)
    b,s,b_loss,s_profit,u,credit,d,v,c,tick=map(F,(b,s,b_loss,s_profit,u,credit,d,v,c,tick))
    if not 0<b<s<=5 or min(b_loss,s_profit,credit,c)<0 or min(d,v,tick)<=0 or d%tick or any((z*100).denominator!=1 for z in (b,s)):
        raise ValueError("domain")
    B=(-(-F(600)//tick)-1)*tick
    if u>v*(s-b)*B: return ()
    rows=[]
    for i in range(int(b*100)+1):
        x=F(i,100)
        for j in range(1,int(s*100)+1):
            y=F(j,100)
            n=b-x-s+y
            if n<=0: continue
            receipt=y*(s_profit-c)
            debit=x*(b_loss+c)
            need=max(F(0),-receipt,debit-receipt)
            if need>credit: continue
            fee=c*(x+y)
            U=u+fee
            end=U+v*n*d
            if end>v*n*B: continue
            rows.append(dict(close_buy=x,close_sell=y,net=n,gross=b+s-x-y,
                fee=fee,credit=need,remaining_credit=credit+receipt-debit,
                deficit=U,worst=end,be=max(F(0),end)/(v*n)))
    return tuple(rows)

def choose(*args,**kw):
    rows=frontier(*args,**kw)
    return min(rows,key=lambda z:(z["worst"],z["gross"],z["credit"])) if rows else None
