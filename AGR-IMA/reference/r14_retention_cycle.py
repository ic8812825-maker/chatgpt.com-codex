"""Conditional flat-to-flat retention cycle, exact first-hit geometry."""
from fractions import Fraction as F
from .r9_ledger import exact

def certify(q,h,n,*,x=150,a=50,b=10,D=300,v=1,c=2,t=0,tick=1):
    exact(q,h,n,x,a,b,D,v,c,t,tick)
    q,h,n,x,a,b,D,v,c,t,tick=map(F,(q,h,n,x,a,b,D,v,c,t,tick))
    if not 0<n<=q or min(h,x,a,b,v,tick)<=0 or q+h>5 or not a<=x or not x+b<D or min(c,t)<0 or any((z*100).denominator!=1 for z in (q,h,n)) or any(z%tick for z in (x,a,b,D)):
        raise ValueError("domain")
    fm=c*q+t
    fh=c*h+t
    z=q-n
    fc=c*z+t if z else F(0)
    fn=c*n+t
    g=v*h*a-2*fh
    f=v*h*b+2*fh
    # One overlay; on success reduce at first return to trigger.
    # On failure disable overlay and retain original main.
    good=g-v*(q*x+n*(D-x))-fm-fc-fn
    bad=-v*q*D-2*fm-f
    good_be=max(F(0),x+fm/(v*q),(fm+v*q*x+fh)/(v*(q+h)),(fm+v*q*x-g)/(v*q),(fm+v*q*x-g+fc+v*n*(D-x))/(v*n))
    bad_be=max(F(0),x+fm/(v*q),(fm+v*q*x+fh+v*(q+h)*b)/(v*(q+h)),(fm+v*q*D+f)/(v*q))
    B=(-(-F(600)//tick)-1)*tick
    # Flat checkpoint earmark: debit all actual losses/fees, credit realized gains.
    # Gross profit on successful overlay is received before main reduction.
    good_credit=max(fm+fh,fm+2*fh-v*h*a, -good,F(0))
    bad_credit=-bad
    return dict(good=good,bad=bad,good_be=good_be,bad_be=bad_be,
                credit=max(good_credit,bad_credit),good_credit=good_credit,
                safe=max(good_be,bad_be)<=B, gross=q+h)

def repeated(z,k):
    """At most k bad blocks before each good; checkpoint certificate."""
    if type(k) is not int or k<0: raise ValueError("domain")
    drift=z["good"]+k*z["bad"]
    return dict(drift=drift,credit=k*(-z["bad"])+z["good_credit"] if k else z["good_credit"],
                positive=z["safe"] and drift>0)
