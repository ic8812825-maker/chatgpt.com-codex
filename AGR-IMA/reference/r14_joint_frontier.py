"""Exact one-trigger joint reduction/overlay frontier, fixed sign."""
from fractions import Fraction as F
from .r9_ledger import exact

def frontier(q,u,credit,cap,*,x=150,d=150,a=50,b=10,v=1,c=2,t=0,tick=1):
    exact(q,u,credit,cap,x,d,a,b,v,c,t,tick)
    q,u,credit,cap,x,d,a,b,v,c,t,tick=map(F,(q,u,credit,cap,x,d,a,b,v,c,t,tick))
    if not 0<q<=cap<=5 or min(x,d,a,b,v,tick)<=0 or a>x or b>=d or min(c,t,credit)<0 or any((z*100).denominator!=1 for z in (q,cap)) or any(z%tick for z in (x,d,a,b)):
        raise ValueError("domain")
    B=(-(-F(600)//tick)-1)*tick
    if u>v*q*B: return ()
    rows=[]
    for i in range(1,int(q*100)+1):
        n=F(i,100)
        z=q-n
        fee=c*z+t if z else F(0)
        need=v*x*z+fee
        U=u+fee
        terminal_fee=c*n+t
        if U+v*n*d>v*n*B or need+v*n*(x+d)+terminal_fee>credit: continue
        for j in range(int((cap-n)*100)+1):
            h=F(j,100)
            fh=c*h+t if h else F(0)
            g=v*h*a-2*fh
            f=v*h*b+2*fh
            if h and g<=0: continue
            end=U+v*n*d+f
            if end>v*n*B or U+fh+v*(n+h)*b>v*(n+h)*B: continue
            required=need+v*n*(x+d)+terminal_fee+f
            if required>credit: continue
            rows.append(dict(main=n,harvest=h,close=z,credit=required,
                worst_deficit=end+terminal_fee,success_deficit=U+v*n*d-g+terminal_fee,
                be=max(F(0),end/(v*n))))
    return tuple(rows)

def choose(*args,**kwargs):
    rows=frontier(*args,**kwargs)
    return min(rows,key=lambda r:(r["worst_deficit"],r["success_deficit"],r["credit"])) if rows else None
