"""Exact relaxed adaptive exposure benchmark, not an executable basket policy."""
from fractions import Fraction as F
from .r9_ledger import exact

def solve(u,steps,*,v=1,tick=1,cap=1,c=0,q0=None):
    exact(u,v,tick,cap,c)
    if q0 is not None: exact(q0)
    if type(steps) is not int or not 1<=steps<=10000 or u<0 or min(v,tick,cap)<=0 or c<0 or cap>5 or (F(cap)*100).denominator!=1 or (q0 is not None and (not 0<q0<=cap or (F(q0)*100).denominator!=1)):
        raise ValueError("domain")
    u,v,tick,cap,c=map(F,(u,v,tick,cap,c))
    B=(-(-F(600)//tick)-1)*tick
    if B<=tick: return None
    # DP: minimum deficit for each terminal net dominates larger deficits.
    states={None if q0 is None else F(q0):(u,())}
    for _ in range(steps):
        nxt={}
        for i in range(1,int(cap*100)+1):
            q=F(i,100)
            for prev,(old,path) in states.items():
                fee=0 if prev is None else c*abs(q-prev)
                end=old+fee+v*q*tick
                if end>v*q*B: continue
                if q not in nxt or end<nxt[q][0]:
                    nxt[q]=(end,path+(q,))
        if not nxt: return None
        states=nxt
    return min(states.values(),key=lambda z:z[0])
