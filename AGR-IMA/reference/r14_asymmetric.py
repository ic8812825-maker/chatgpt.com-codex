"""Exact asymmetric retention, two branches, flat checkpoints."""
from fractions import Fraction as F
from .r14_retention_cycle import certify

def frontier(q,h,n,**kw):
    z=certify(q,h,n,**kw)
    q,h,n=map(F,(q,h,n))
    x,a,b,D,v,c,t,tick=(F(kw.get(k,d)) for k,d in zip(("x","a","b","D","v","c","t","tick"),(150,50,10,300,1,2,0,1)))
    fm=c*q+t
    fh=c*h+t
    failure=v*h*b+2*fh
    y=x+b
    u=fm+v*q*y+failure
    B=(-(-F(600)//tick)-1)*tick
    prefix=max(x+fm/(v*q),(fm+v*q*x+fh+v*(q+h)*b)/(v*(q+h)),u/(v*q))
    rows=[]
    for i in range(1,int(q*100)+1):
        m=F(i,100)
        fee=c*(q-m)+t if m<q else F(0)
        end=u+fee+v*m*(D-y)
        be=max(prefix,end/(v*m))
        loss=end+c*m+t
        if max(be,z["good_be"])<=B:
            rows.append(dict(bad_main=m,loss=loss,good=z["good"],drift=z["good"]-loss,
                bad_be=be,good_be=z["good_be"],credit=loss+z["good_credit"],
                gross=q+h))
    return tuple(rows)

def choose(*args,**kw):
    rows=frontier(*args,**kw)
    return min(rows,key=lambda z:z["loss"]) if rows else None
