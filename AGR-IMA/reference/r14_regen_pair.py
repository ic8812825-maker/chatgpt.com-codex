"""Delayed paired expansion, conditional endpoint certificate."""
from fractions import Fraction as F
from .r9_ledger import exact

def evaluate(m,h,q,s,u,*,d=300,v=1,c=0,t=0,tick=1):
    exact(m,h,q,s,u,d,v,c,t,tick)
    if not 0<q<h<m or not 0<s<d or min(v,tick)<=0 or min(c,t)<0 or any((F(z)*100).denominator!=1 for z in (m,h,q)) or s%tick or d%tick:
        raise ValueError("domain")
    m,h,q,s,u,d,v,c,t,tick=map(F,(m,h,q,s,u,d,v,c,t,tick))
    n=m-h
    f1=c*(m-q)+t
    f2=c*h+t
    f3=c*(h-q)+t
    f4=c*q+t
    f5=f1
    fees=f1+f2+f3+f4+f5
    gain=v*(q*s-n*(d+s))-fees
    cash=-f1-f2
    low=cash
    for z in (v*(h-q)*(d+s)-f3,v*q*s-f4,-v*(m-q)*(d+s)-f5):
        cash+=z
        low=min(low,cash)
    be=max(F(0),u/(v*q),(u-v*q*s+f1)/(v*m),
           (u-v*q*s+f1+f2+v*n*(d+s))/(v*n),(u-gain)/(v*q))
    failure_be=max(F(0),u/(v*q)+d)
    E=(-(-F(600)//tick)-1)*tick
    return dict(gain=gain,fees=fees,credit=-min(0,low),net=n,gross=m+h,
                success_be=be,failure_be=failure_be,failure_loss=v*q*d,
                success_safe=be<=E,failure_safe=failure_be<=E,
                repeatable=gain>=0 and be<=E)
