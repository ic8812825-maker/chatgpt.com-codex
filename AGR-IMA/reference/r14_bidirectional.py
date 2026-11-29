"""Exact two-outcome minimax at a trigger, same OWN epoch."""
from fractions import Fraction as F
from dataclasses import dataclass
from .r9_ledger import exact

@dataclass(frozen=True)
class Action:
    overlay: F
    up: F
    down: F
    worst: F

def frontier(q,u,up,down,remaining,credit,cap,*,v=1,c=0,t=0,tick=1):
    exact(q,u,up,down,remaining,credit,cap,v,c,t,tick)
    if min(q,up,down,remaining,v,tick)<=0 or down>=remaining or min(c,t,credit)<0 or not q<=cap<=100 or any((F(z)*100).denominator!=1 for z in (q,cap)) or any(z%tick for z in (up,down,remaining)):
        raise ValueError("domain")
    E=(-(-F(600)//tick)-1)*tick
    out=[]
    for i in range(-int((cap-q)*100),int((cap-q)*100)+1):
        h=F(i,100)
        net=q+h
        if net<=0:
            continue
        fee=c*abs(h)+t if h else F(0)
        # Reserve baseline closing fee and worst overlay realized loss plus fees.
        need=c*q+t+2*fee+max(0,-v*h*up,v*h*down)
        if need>credit or u>v*q*E:
            continue
        if u+fee+v*net*down>v*net*E:
            continue
        # After either barrier, close overlay and hold baseline to adverse wall.
        if u+v*q*remaining+2*fee+max(-v*h*up,v*h*down)>v*q*E:
            continue
        # Immediate post-close at either barrier is covered by wall envelope.
        a=v*net*up-2*fee
        b=-v*net*down-2*fee
        out.append(Action(h,a,b,min(a,b)))
    return tuple(out)

def choose(*args,**kw):
    xs=frontier(*args,**kw)
    return max(xs,key=lambda x:(x.worst,-abs(x.overlay))) if xs else None
