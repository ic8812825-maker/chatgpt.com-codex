"""Exact endpoint funded close-only exits from a neutral two-leg basket."""
from fractions import Fraction as F
from dataclasses import dataclass
from .r9_ledger import exact
from .r14_neutral_exit import feasible_exit

@dataclass(frozen=True)
class Exit:
    net: F
    gross: F
    credit: F
    deficit: F
    worst_deficit: F

def exits(volume,buy_entry,sell_entry,mark,deficit,distance,*,direction,credit=0,point_value=1,cost_per_lot=0,net_cap=5):
    """Close opposite leg only, with full same-mark fill.
    Credit is an assumed verified eligible pool, not a provenance certificate.
    Zero liquidation estimate; no fixed ticket fees.
    """
    exact(volume,buy_entry,sell_entry,mark,deficit,distance,credit,point_value,cost_per_lot,net_cap)
    if type(direction) is not int or direction not in (-1,1) or not 0<volume<=5 or (F(volume)*100).denominator!=1 or min(distance,credit,cost_per_lot,net_cap)<0 or point_value<=0:
        raise ValueError("domain")
    pnl_per_lot=point_value*(sell_entry-mark if direction==1 else mark-buy_entry)
    for i in range(1,int(min(volume,net_cap)*100)+1):
        q=F(i,100)
        remaining=credit+q*(pnl_per_lot-cost_per_lot)
        if remaining<0 or not feasible_exit(deficit,q,distance,point_value=point_value,cost_per_lot=cost_per_lot):
            continue
        u=deficit+q*cost_per_lot
        yield Exit(direction*q,2*volume-q,remaining,u,u+point_value*q*distance)
