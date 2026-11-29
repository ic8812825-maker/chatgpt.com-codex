"""Exact analytical bounds for same-mark reversal; no execution adapter."""
from dataclasses import dataclass
from fractions import Fraction as F
from .r9_ledger import exact
from .r14_journal import grid_be_pass

@dataclass(frozen=True)
class Crossing:
    net: F
    deficit: F
    be: F | None
    safe: bool

def crossing_profile(net, deficit, target, *, point_value=1, tick=1,
                     cost_per_lot=0, ticket_fee=0, max_units=500):
    """Every observed cumulative fill of a single opposite opening.
    Costs assume one ticket and linear incremental effective cost.
    No funding, gross, margin or liveness certificate.
    """
    exact(net,deficit,target,point_value,tick,cost_per_lot,ticket_fee)
    if net==0 or target*net>=0 or min(point_value,tick)<=0 or min(cost_per_lot,ticket_fee)<0:
        raise ValueError("invalid crossing")
    units=abs(target-net)*100
    if type(max_units) is not int or not 1<=units<=max_units or F(units).denominator!=1 or F(net*100).denominator!=1:
        raise ValueError("bounded grid required")
    rows=[]
    for i in range(int(units)+1):
        x=F(i,100)
        q=net-x if net>0 else net+x
        u=deficit+cost_per_lot*x+(ticket_fee if i else 0)
        be=F(0) if u<=0 else F(u)/(abs(q)*point_value) if q else None
        rows.append(Crossing(q,u,be,grid_be_pass(be,tick)))
    return tuple(rows)

def required_favorable_distance(net, deficit, *, point_value=1, crossing_cost=0):
    """Distance to fund OWN deficit and a specified effective cost buffer.
    Assumes fixed exposure, constant liquidation estimate and no intervening costs.
    """
    exact(net,deficit,point_value,crossing_cost)
    if net==0 or point_value<=0 or crossing_cost<0:
        raise ValueError("invalid recovery segment")
    return F(max(0,deficit+crossing_cost))/(abs(net)*point_value)

def sufficient_crossing_buffer(net, target, *, cost_per_lot=0, ticket_fee=0):
    """Sufficient, not necessary: OWN deficit stays nonpositive at every fill."""
    exact(net,target,cost_per_lot,ticket_fee)
    if net*target>=0 or min(cost_per_lot,ticket_fee)<0:
        raise ValueError("invalid crossing")
    return abs(target-net)*cost_per_lot+ticket_fee
