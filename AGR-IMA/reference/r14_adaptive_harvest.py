"""Exact risk-first overlay admission, including HOLD."""
from fractions import Fraction as F
from dataclasses import dataclass
from .r9_ledger import exact

@dataclass(frozen=True)
class Choice:
    lot: F
    gain: F
    failure: F
    credit: F

def choose(q,u,remaining,credit,cap,a,b,*,v=1,c=0,t=0,tick=1):
    """At trigger, u is signed OWN deficit, credit verified available earmark.
    Baseline stays open to adverse endpoint; reserve its closing fee.
    No more overlays assumed for the safety certificate.
    """
    exact(q,u,remaining,credit,cap,a,b,v,c,t,tick)
    if min(q,remaining,a,b,v,tick)<=0 or b>=remaining or min(credit,c,t)<0 or not q<=cap<=100 or any((F(z)*100).denominator!=1 for z in (q,cap)) or any(z%tick for z in (remaining,a,b)):
        raise ValueError("domain")
    B=(-(-F(600)//tick)-1)*tick
    close=c*q+t
    if u+v*q*remaining>v*q*B or credit<close:
        return None
    best=Choice(F(0),F(0),F(0),close)
    for i in range(1,int((cap-q)*100)+1):
        h=F(i,100)
        fee=c*h+t
        g=v*h*a-2*fee
        f=v*h*b+2*fee
        if g<=0 or close+f>credit:
            continue
        if u+v*q*remaining+f>v*q*B:
            continue
        if u+v*(q+h)*b+fee>v*(q+h)*B:
            continue
        if g>best.gain:
            best=Choice(h,g,f,close+f)
    return best
