"""Exact matched-volume optimum with uniform linear close costs."""
from dataclasses import dataclass
from fractions import Fraction as F
from .r9_ledger import exact

@dataclass(frozen=True)
class Leg:
    id: str
    lots: F
    entry: F

@dataclass(frozen=True)
class Match:
    buy: str
    sell: str
    lots: F
    reserve: F

def optimize(legs, *, point_value=1, cost_per_lot=0):
    """Maximize net realized proceeds over equal BUY/SELL reductions.
    Tie: minimize turnover by omitting zero-profit matches.
    Full same-mark batch; no execution-prefix or funding certificate.
    """
    exact(point_value,cost_per_lot)
    if type(legs) is not tuple or not 1<=len(legs)<=5 or point_value<=0 or cost_per_lot<0:
        raise ValueError("domain")
    for l in legs:
        if type(l) is not Leg or type(l.id) is not str or not l.id:
            raise ValueError("leg")
        exact(l.lots,l.entry)
        if not l.lots or (F(l.lots)*100).denominator!=1:
            raise ValueError("lot grid")
    if len({l.id for l in legs})!=len(legs):
        raise ValueError("duplicate leg")
    buys=[[l,abs(l.lots)] for l in sorted(legs,key=lambda l:(l.entry,l.id)) if l.lots>0]
    sells=[[l,abs(l.lots)] for l in sorted(legs,key=lambda l:(-l.entry,l.id)) if l.lots<0]
    i=j=0
    result=[]
    while i<len(buys) and j<len(sells):
        b,x=buys[i]
        s,y=sells[j]
        gain=point_value*(s.entry-b.entry)-2*cost_per_lot
        if gain<=0:
            break
        z=min(x,y)
        result.append(Match(b.id,s.id,z,z*gain))
        buys[i][1]-=z
        sells[j][1]-=z
        if not buys[i][1]: i+=1
        if not sells[j][1]: j+=1
    return tuple(result)
