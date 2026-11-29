"""Exact two-leg close-only reversal frontier; transition endpoints only."""
from fractions import Fraction as F
from dataclasses import dataclass
from .r9_ledger import exact

@dataclass(frozen=True)
class Route:
    close_main: F
    close_comp: F
    net: F
    gross: F
    fees: F
    credit: F
    end_deficit: F

def frontier(m,h,loss,profit,u,credit,*,d=300,v=1,c=0,t=0,tick=1):
    """loss/profit are positive money per lot at current mark.
    Close profitable compensation first, then losing main. No new tickets.
    u is signed OWN deficit, including all existing realized PnL.
    """
    exact(m,h,loss,profit,u,credit,d,v,c,t,tick)
    if not 0<h<m<=5 or min(loss,profit,credit,c,t)<0 or min(d,v,tick)<=0 or d%tick or any((F(z)*100).denominator!=1 for z in (m,h)):
        raise ValueError("domain")
    E=(-(-F(600)//tick)-1)*tick
    out=[]
    for i in range(1,int(m*100)+1):
        x=F(i,100)
        for j in range(int(h*100)+1):
            y=F(j,100)
            n=h-y-m+x
            if n<=0: continue
            fy=c*y+t if y else F(0)
            fx=c*x+t
            need=max(0,fy-profit*y,fy+fx+loss*x-profit*y)
            if need>credit: continue
            end=u+fx+fy+v*n*d
            if end>v*n*E: continue
            out.append(Route(x,y,-n,m+h-x-y,fx+fy,need,end))
    return tuple(out)

def choose(*args,**kw):
    xs=frontier(*args,**kw)
    return min(xs,key=lambda z:(z.end_deficit,z.gross,z.credit)) if xs else None
