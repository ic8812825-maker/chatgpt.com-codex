"""One-trigger safe lot frontier with explicit stop/disable action."""
from fractions import Fraction as F
from .r9_ledger import exact

def choose(q,p,credit,cap,*,a=50,b=10,x=150,d=300,v=1,c=2,t=0,tick=1):
    exact(q,p,credit,cap,a,b,x,d,v,c,t,tick)
    q,p,credit,cap,a,b,x,d,v,c,t,tick=map(F,(q,p,credit,cap,a,b,x,d,v,c,t,tick))
    if min(q,a,b,x,d,v,tick)<=0 or not a<=x or not x+b<d or min(c,t,credit)<0 or not q<=cap<=5 or any((z*100).denominator!=1 for z in (q,cap)) or any(z%tick for z in (a,b,x,d)):
        raise ValueError("domain")
    B=(-(-F(600)//tick)-1)*tick
    fm=c*q+t
    L=v*q*d+2*fm
    if fm+v*q*d-p>v*q*B or credit<L:
        return None
    best=dict(h=F(0),gain=F(0),failure=F(0),end_be=max(F(0),(fm+v*q*d-p)/(v*q)))
    for i in range(1,int((cap-q)*100)+1):
        h=F(i,100)
        fh=c*h+t
        g=v*h*a-2*fh
        f=v*h*b+2*fh
        end=(fm+v*q*d-p+f)/(v*q)
        overlay=(fm+v*q*(x+b)-p+fh+v*h*b)/(v*(q+h))
        if g>best["gain"] and max(end,overlay)<=B and credit>=L+f:
            best=dict(h=h,gain=g,failure=f,end_be=max(F(0),end))
    return best
