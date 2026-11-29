"""Conditional repeating retained-entry structural cycle."""
from fractions import Fraction as F
from .r9_ledger import exact

def certify(m,h,q,s,u,*,d=300,v=1,c=0,t=0,tick=1):
    exact(m,h,q,s,u,d,v,c,t,tick)
    if not 0<q<h<m or min(s,d,v,tick)<=0 or s>=d or min(c,t)<0 or any((F(z)*100).denominator!=1 for z in (m,h,q)) or s%tick or d%tick:
        raise ValueError("domain")
    f1=c*(m-q)+t
    f2=c*h+t
    f3=c*(h-q)+t
    f4=c*q+t
    f5=c*(m-q)+t
    fees=f1+f2+f3+f4+f5
    gain=v*(h*s-(m-h)*d)-fees
    # Old retained ticket has favorable entry distance d+s at anchor.
    receipts=(v*(h-q)*(d+s)-f3,v*q*s-f4,-v*(m-q)*d-f5)
    cash=-f1-f2
    low=cash
    for z in receipts:
        cash+=z
        low=min(low,cash)
    be=max(F(0),F(u)/(v*q),F(u+f1)/(v*m),
           F(u+f1+f2-v*(h*s-(m-h)*d))/(v*(m-h)),
           F(u-gain)/(v*q))
    return dict(gain=gain,fees=fees,credit=-min(0,low),be=be,
                repeatable=gain>=0 and -(-be//tick)*tick<600,
                gross=m+h)
