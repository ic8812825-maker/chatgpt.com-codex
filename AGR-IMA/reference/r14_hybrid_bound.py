"""Exact adverse-horizon lower bound and attaining reset benchmark."""
from fractions import Fraction as F
from .r9_ledger import exact

def bound(n,*,v=1,d=300,q=F(1,100),c=0):
    exact(n,v,d,q,c)
    if type(n) is not int or n<0 or min(v,d,q)<=0 or c<0 or (F(q)*100).denominator!=1:
        raise ValueError("domain")
    return n*q*(v*d+2*c)

def reset_benchmark(n,credit,*,v=1,d=300,q=F(1,100),c=0,t=0,tick=1):
    """Pre-entry flat checkpoints; F3 credit; exact fills; no carry/reserve estimate.
    Each epoch opens inward/outward as required, suffers d adverse, closes flat.
    Next epoch reverses. Returns required credit, worst active BE, feasibility.
    """
    exact(credit,t,tick)
    loss=bound(n,v=v,d=d,q=q,c=c)+2*n*t
    if min(credit,t)<0 or tick<=0 or d%tick:
        raise ValueError("domain")
    be=d+F(c*q+t)/(v*q)
    return loss,be,credit>=loss and -(-be//tick)*tick<600
