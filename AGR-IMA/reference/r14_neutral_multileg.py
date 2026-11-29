"""Exact bounded enumeration of close-only neutral release, cents and lot units."""
from itertools import product

def frontier(legs,mark,u,credit,*,d=300,c=2,cap=150,max_candidates=200000):
    if type(legs) is not tuple or not 1<=len(legs)<=5: raise ValueError("legs")
    if any(type(q) is not int or type(e) is not int or q==0 for q,e in legs): raise ValueError("legs")
    if sum(q for q,e in legs)!=0 or sum(abs(q) for q,e in legs)>cap: raise ValueError("neutral")
    if any(type(v) is not int for v in (mark,u,credit,d,c,cap,max_candidates)) or min(credit,d,c)<0 or not 0<=d<599: raise ValueError("domain")
    count=1
    for q,e in legs: count*=abs(q)+1
    if count>max_candidates: raise ValueError("resource bound")
    best={}
    for amounts in product(*(range(abs(q)+1) for q,e in legs)):
        net=-sum((1 if q>0 else -1)*a for (q,e),a in zip(legs,amounts))
        if not net: continue
        fee=c*sum(amounts)
        pnl=sum(a*((1 if q>0 else -1)*(mark-e)-c) for (q,e),a in zip(legs,amounts))
        need=max(0,-pnl)
        end=u+fee+abs(net)*d
        if need>credit or end>599*abs(net): continue
        row=(fee+abs(net)*d,need,sum(abs(q) for q,e in legs)-sum(amounts),amounts,net,end)
        sign=1 if net>0 else -1
        if sign not in best or row<best[sign]: best[sign]=row
    return best
