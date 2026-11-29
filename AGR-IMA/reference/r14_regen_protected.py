"""Causal delayed expansion: conditional regeneration and failure envelope."""
from fractions import Fraction as F
from .r9_ledger import exact

def evaluate(m,h,q,s,a,u,*,d=300,v=1,c=0,t=0,tick=1):
    exact(m,h,q,s,a,u,d,v,c,t,tick)
    if not 0<q<h<m or not 0<=a<=s<d or min(s,d,v,tick)<=0 or min(c,t)<0 or any((F(z)*100).denominator!=1 for z in (m,h,q)) or any(z%tick for z in (s,a,d)):
        raise ValueError("domain")
    m,h,q,s,a,u,d,v,c,t,tick=map(F,(m,h,q,s,a,u,d,v,c,t,tick))
    f1=c*(m-q)+t
    f2=c*h+t
    f3=c*(h-q)+t
    f4=c*q+t
    f5=c*(m-q)+t
    fees=f1+f2+f3+f4+f5
    gain=v*(h*s-(m-h)*d-(m-q)*a)-fees
    # First hit +a or -d; after +a first hit +s or -d.
    fail_before=v*q*d
    fail_after=v*(m*d+(m-q)*a)+f1
    success_be=max(F(0),u/(v*q),(u-v*q*a+f1)/(v*m),
        (u+f1+f2-v*(h*s-(m-h)*d-(m-q)*a))/(v*(m-h)),
        (u-gain)/(v*q))
    fail_before_be=max(F(0),(u+fail_before)/(v*q))
    fail_after_be=max(F(0),(u+fail_after)/(v*m))
    cash=-f1-f2
    low=cash
    for z in (v*(h-q)*(d+s)-f3,v*q*s-f4,-v*(m-q)*(d+a)-f5):
        cash+=z
        low=min(low,cash)
    return dict(gain=gain,fees=fees,credit=-min(0,low),success_be=success_be,
        fail_before=fail_before,fail_after=fail_after,
        fail_before_be=fail_before_be,fail_after_be=fail_after_be,
        success_safe=-(-success_be//tick)*tick<600,
        failure_safe=-(-max(fail_before_be,fail_after_be)//tick)*tick<600)

def frontier(m,h,q,s,u,**kw):
    tick=kw.get("tick",1)
    exact(s,tick)
    if tick<=0 or s<=0 or s%tick or s/tick>10000:
        raise ValueError("grid bound")
    return tuple((i*tick,evaluate(m,h,q,s,i*tick,u,**kw)) for i in range(int(s/tick)+1))
