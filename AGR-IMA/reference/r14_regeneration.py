"""Exact rolling hedge regeneration benchmark, full same-mark executions."""
from fractions import Fraction as F
from dataclasses import dataclass
from .r9_ledger import exact

@dataclass(frozen=True)
class Cycle:
    gain: F
    credit_change: F
    required_credit: F
    worst_own_deficit: F
    gross: F

def cycle(volume, distance, *, point_value=1, cost=0, adverse=False):
    """Start neutral BUY/SELL q at anchor a, close opposite at a,
    move +/-D, reopen opposite at destination, close both and reopen
    neutral pair at destination. Six operations of q each.
    This normalized checkpoint resets OWN only after actual flat.
    Credit model: prior/current profit eligible (F2), no initial inflow.
    """
    exact(volume,distance,point_value,cost)
    if volume<=0 or (F(volume)*100).denominator!=1 or distance<=0 or point_value<=0 or cost<0 or type(adverse) is not bool:
        raise ValueError("domain")
    q=volume; f=q*cost; move=q*point_value*distance*(-1 if adverse else 1)
    flows=(-f, -f, move-f, -f, -f, -f)
    running=F(0); low=F(0)
    for x in flows:
        running+=x; low=min(low,running)
    # OWN starts with zero deficit before the first close; the new
    # epoch has two opening fees. Peak deficit includes all endpoints.
    worst=max(2*f, f-min(0,move), 2*f-move, 3*f-move,4*f-move)
    return Cycle(running,running,-low,worst,2*q)
