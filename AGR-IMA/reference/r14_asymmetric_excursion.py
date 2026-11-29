"""Conditional retained-entry cycle with bounded adverse excursions."""
from fractions import Fraction as F
from .r9_ledger import exact
from .r14_asymmetric_cycle import certify

def audit(q,h,A,*,d=300,v=1,c=2,t=0,tick=1):
    exact(q,h,A,d,v,c,t,tick)
    q,h,A,d,v,c,t,tick=map(F,(q,h,A,d,v,c,t,tick))
    if A<0 or tick<=0 or A%tick: raise ValueError("excursion")
    z=certify(q,h,d=d,v=v,c=c,t=t,tick=tick)
    B=(-(-F(600)//tick)-1)*tick
    fee=2*c*q+t
    step=v*q*d-fee
    be=z["be"]
    worst=be+A
    return dict(**z,excursion=A,worst_be=worst,
                excursion_safe=worst<=B and step>=0,
                positive_regeneration=worst<=B and step>0,
                mandatory_300_compatible=A<d and d==300,
                peak_drawdown_bound=v*q*(d+A)+fee,
                adverse_loss=v*q*A,
                max_excursion=B-be)

def adverse_bound(n,q,*,d=300,v=1,c=2):
    exact(q,d,v,c)
    q,d,v,c=map(F,(q,d,v,c))
    if type(n) is not int or n<0 or min(q,d,v)<=0 or c<0: raise ValueError("domain")
    return n*q*(v*d+2*c)
