"""Exact single-adjustment protection frontier, unchanged OWN epoch."""
from fractions import Fraction as F
from dataclasses import dataclass
from .r9_ledger import exact

@dataclass(frozen=True)
class Choice:
    net: F
    fee: F
    deficit: F
    worst_be: F

def frontier(u,q0,d,*,v=1,c=0,t=0,tick=1):
    exact(u,q0,d,v,c,t,tick)
    if u<0 or not 0<q0<=100 or min(d,v,tick)<=0 or min(c,t)<0 or (F(q0)*100).denominator!=1 or d%tick:
        raise ValueError("domain")
    B=(-(-F(600)//tick)-1)*tick
    out=[]
    for i in range(1,int(q0*100)+1):
        q=F(i,100)
        fee=c*(q0-q)+t if q<q0 else F(0)
        end=u+fee+v*q*d
        be=F(end)/(v*q)
        if be<=B:
            out.append(Choice(q,fee,end,be))
    return tuple(out)

def optimum(u,q0,d,**kw):
    xs=frontier(u,q0,d,**kw)
    return min(xs,key=lambda x:(x.deficit,x.net)) if xs else None
