"""Causal first-hit hybrid benchmark, exact rational arithmetic."""
from fractions import Fraction as F
from dataclasses import dataclass
from .r9_ledger import exact

@dataclass(frozen=True)
class Certificate:
    gain: F
    loss: F
    own_be: F
    gross: F
    bootstrap: F
    block_gain: F

def certify(m,h,s,b,k,*,v=1,c=0,t=0,tick=1):
    exact(m,h,s,b,k,v,c,t,tick)
    if not 0<h<m or not 0<s<300 or not 0<b<=300 or type(k) is not int or k<0 or min(v,tick)<=0 or min(c,t)<0 or any((F(x)*100).denominator!=1 for x in (m,h)) or any(x%tick for x in (s,b,300)):
        raise ValueError("domain")
    q=m-h
    fm=c*m+t
    fh=c*h+t
    loss=v*m*b+2*fm
    gain=v*(h*s-q*b)-2*(fm+fh)
    be=max(b+F(fm)/(v*m),F(max(0,fm+fh-v*(h*s-q*b)))/(v*q))
    if gain<=0 or -(-be//tick)*tick>=600:
        raise ValueError("active certificate")
    # Profit-first liquidation at either endpoint. Reserve covers both
    # openings and any shortfall on the first profitable close.
    good_credit=fm+fh+max(0,fh-v*h*(s+b),fm-v*m*300)
    block=gain-k*loss
    if block<0:
        raise ValueError("negative block drift")
    return Certificate(gain,loss,be,m+h,k*loss+good_credit,block)
