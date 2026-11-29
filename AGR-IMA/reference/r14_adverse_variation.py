"""Exact adverse-path budget bounds, not a market simulator."""
from fractions import Fraction as F
from .r9_ledger import exact

def loss_bound(distances, *, min_net=F(1,100), point_value=1, min_cost=0):
    if type(distances) is not tuple or len(distances)>100000:
        raise ValueError("bounded tuple")
    exact(min_net,point_value,min_cost,*distances)
    if min_net<=0 or point_value<=0 or min_cost<0 or any(d<=0 for d in distances):
        raise ValueError("positive adverse distances required")
    return min_net*point_value*sum(distances)+len(distances)*min_cost

def max_steps(budget, distance, *, min_net=F(1,100), point_value=1,min_cost=0):
    exact(budget)
    if budget<0:
        raise ValueError("budget")
    return int(F(budget)/loss_bound((distance,),min_net=min_net,point_value=point_value,min_cost=min_cost))

def next_adverse(mark,net,low,high,tick):
    """One-tick adversary in a bounded interval; None means blocked by wall."""
    exact(mark,net,low,high,tick)
    if not low<=mark<=high or tick<=0 or not net or (mark-low)%tick or (high-low)%tick:
        raise ValueError("grid")
    p=mark-tick if net>0 else mark+tick
    return p if low<=p<=high else None
