"""Exact endpoint funding audit for full liquidation and restart."""
from fractions import Fraction as F
from dataclasses import dataclass
from .r9_ledger import Ledger, exact

@dataclass(frozen=True)
class Audit:
    profit: F
    loss: F
    fees: F
    required_credit: F
    equity_change: F
    funded: bool

def audit(state, new_lots, *, c=0, ticket=0, credit=0):
    exact(c,ticket,credit)
    if type(state) is not Ledger or not 1<=len(state.legs)<=5 or type(new_lots) is not tuple or not 1<=len(new_lots)<=5:
        raise ValueError("domain")
    exact(*new_lots)
    if min(c,ticket,credit)<0 or any(not q or (F(q)*100).denominator!=1 for q in new_lots+tuple(x.lots for x in state.legs)):
        raise ValueError("grid or cost")
    if state.net*sum(new_lots)>=0:
        raise ValueError("reversal required")
    pnl=tuple(state.point_value*x.lots*(state.mark-x.entry) for x in state.legs)
    p=sum(max(0,x) for x in pnl)
    l=sum(max(0,-x) for x in pnl)
    fees=c*(state.gross+sum(map(abs,new_lots)))+ticket*(len(state.legs)+len(new_lots))
    need=max(0,l+fees-p)
    return Audit(p,l,fees,need,-fees,credit>=need)

def common_entry_bound(net,gross,distance,*,v=1,c=0,ticket=0,count=1):
    exact(net,gross,distance,v,c,ticket)
    if not 0<net<=gross or min(distance,v)<=0 or min(c,ticket)<0 or type(count) is not int or not 1<=count<=5:
        raise ValueError("domain")
    return v*net*distance+2*c*gross+2*ticket*count
