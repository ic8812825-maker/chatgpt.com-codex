"""Exact relaxed adverse-distance optimization, same OWN epoch."""
from fractions import Fraction as F
from .r9_ledger import exact

def frontier(u,*,cap=1,v=1,c=2,tick=1,max_distance=300):
    exact(u,cap,v,c,tick,max_distance)
    u,cap,v,c,tick,max_distance=map(F,(u,cap,v,c,tick,max_distance))
    if u<0 or not 0<cap<=5 or min(v,tick,max_distance)<=0 or c<0 or max_distance>300 or max_distance%tick or (cap*100).denominator!=1 or max_distance/tick>3000:
        raise ValueError("domain")
    B=(-(-F(600)//tick)-1)*tick
    rows=[]
    for i in range(1,int(max_distance/tick)+1):
        d=i*tick
        # Equal magnitude sign flip: turnover 2q. This is a relaxed
        # per-step benchmark, not a route from an arbitrary previous net.
        a=v*(B-d)-2*c
        if a<=0: continue
        q=F(max(1,-(-100*u//a)),100)
        if q>cap: continue
        loss=q*(v*d+2*c)
        rows.append(dict(distance=d,net=q,loss=loss,end=u+loss,loss_per_point=loss/d,be=(u+loss)/(v*q)))
    return tuple(rows)

def choose(u,**kw):
    rows=frontier(u,**kw)
    return min(rows,key=lambda z:(z["loss_per_point"],z["loss"],z["distance"])) if rows else None
