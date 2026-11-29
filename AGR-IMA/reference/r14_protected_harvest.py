"""Exact protected harvest block and conservative prefix certificate."""
from fractions import Fraction as F
from .r9_ledger import exact

def certify(q,h,a,b,x,k,j,*,d=300,v=1,c=0,t=0,tick=1):
    exact(q,h,a,b,x,k,j,d,v,c,t,tick)
    if min(q,h,a,b,x,d,v,tick)<=0 or not a<=x or not x+b<d or min(c,t)<0 or any(type(n) is not int or n<0 for n in (k,j)) or any((F(z)*100).denominator!=1 for z in (q,h)) or any(z%tick for z in (a,b,x,d)):
        raise ValueError("domain")
    fm=c*q+t
    fh=c*h+t
    g=v*h*a-2*fh
    f=v*h*b+2*fh
    l=v*q*d+2*fm
    # Require positive successful attempts for prefix bound.
    if g<=0:
        raise ValueError("nonpositive harvest")
    # All failures may precede successes; open overlay stays inside its barriers.
    base_u=fm+v*q*d+j*f
    overlay_u=fm+v*q*(x+b)+j*f+fh+v*h*b
    be=max(F(base_u)/(v*q),F(overlay_u)/(v*(q+h)))
    credit=l+j*f+fh
    return dict(gain=g,failure=f,baseline=l,drift=k*g-j*f-l,
                worst_be_bound=be,active_safe=-(-be//tick)*tick<600,
                sufficient_credit=credit,gross=q+h)
