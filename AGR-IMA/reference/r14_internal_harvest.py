"""Conditional causal excursion harvesting with positive net throughout."""
from fractions import Fraction as F
from .r9_ledger import exact

def certificate(q,h,a,k,*,d=300,v=1,c=0,t=0):
    exact(q,h,a,k,d,v,c,t)
    if min(q,h,a,d,v)<=0 or a>=d or min(c,t)<0 or type(k) is not int or k<0 or any((F(x)*100).denominator!=1 for x in (q,h)):
        raise ValueError("domain")
    fee=c*h+t
    gain=v*h*a-2*fee
    loss=v*q*d+2*(c*q+t)
    return gain,loss,k*gain-loss

def minimum_excursions(q,h,a,**kw):
    g,l,_=certificate(q,h,a,0,**kw)
    return None if g<=0 else int(l//g)+1
