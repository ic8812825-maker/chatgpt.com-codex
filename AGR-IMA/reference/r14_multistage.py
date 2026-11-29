"""Finite causal first-hit stages; exact flat-to-flat money certificate."""
from fractions import Fraction as F
from itertools import product
from .r9_ledger import exact

def audit(q,cap,stages,*,D=300,v=1,c=2,tick=1):
    exact(q,cap,D,v,c,tick)
    q,cap,D,v,c,tick=map(F,(q,cap,D,v,c,tick))
    if not 0<q<cap<=5 or min(D,v,tick)<=0 or c<0 or any((z*100).denominator!=1 for z in (q,cap)) or D%tick or type(stages) is not tuple or not 1<=len(stages)<=8:
        raise ValueError("domain")
    ss=[]
    prev=0
    for x,a,b,h in stages:
        exact(x,a,b,h)
        x,a,b,h=map(F,(x,a,b,h))
        if not prev<x or not 0<a<=x or not 0<b or x+b>=D or not 0<h<=cap-q or (h*100).denominator!=1 or any(z%tick for z in (x,a,b)) or v*a<=2*c:
            raise ValueError("stage")
        ss.append((x,a,b,h))
        prev=x+b
    B=(-(-F(600)//tick)-1)*tick
    rows=[]
    for outcomes in product((False,True),repeat=len(ss)):
        p=F(0)
        cash=-c*q
        credit=-cash
        be=F(0)
        for (x,a,b,h),win in zip(ss,outcomes):
            u=c*q+v*q*x-p
            be=max(be,u/(v*q))
            cash-=c*h
            credit=max(credit,-cash)
            move=a if win else -b
            be=max(be,(u+c*h+v*(q+h)*(b-tick if win else b))/(v*(q+h)))
            cash+=v*h*move-c*h
            credit=max(credit,-cash)
            p+=v*h*move-2*c*h
            be=max(be,(c*q+v*q*(x-move)-p)/(v*q))
        be=max(be,(c*q+v*q*D-p)/(v*q))
        cash-=v*q*D+c*q
        credit=max(credit,-cash)
        rows.append(dict(outcomes=outcomes,gain=cash,credit=credit,be=be,safe=be<=B))
    return tuple(rows)
