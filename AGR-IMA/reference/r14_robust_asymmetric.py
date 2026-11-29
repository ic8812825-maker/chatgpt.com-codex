"""Closed-form optimum for fixed MAIN, no reductions, linear costs."""
from fractions import Fraction as F
from .r9_ledger import exact

def optimize(q,b,cap,*,D=300,v=1,c=2,tick=1):
    exact(q,b,cap,D,v,c,tick)
    q,b,cap,D,v,c,tick=map(F,(q,b,cap,D,v,c,tick))
    if not 0<q<cap<=5 or min(b,D,v,tick)<=0 or c<0 or any(z%tick for z in (b,D)) or any((z*100).denominator!=1 for z in (q,cap)):
        raise ValueError("domain")
    B=(-(-F(600)//tick)-1)*tick
    x=D-b-tick
    if x<=0 or v*x<=2*c: return None
    h=F(min((cap-q)*100//1, (100*q*(v*(B-D)-c))//(v*b+2*c)),100)
    if h<=0: return None
    L=v*q*D+2*c*q+h*(v*b+2*c)
    G=h*(v*x-2*c)-v*q*D-2*c*q
    be=D+c/v+h*(v*b+2*c)/(v*q)
    # Prefix reserve: bad branch loses L; good branch needs opening fees
    # or its final loss, whichever is greater.
    credit=max(c*(q+h),-G,F(0))
    K=max(0,-(-G//L)-1)
    return dict(q=q,h=h,x=x,a=x,b=b,gain=G,loss=L,be=be,
                max_bad=K,drift=G-K*L,credit=K*L+credit,gross=q+h)
