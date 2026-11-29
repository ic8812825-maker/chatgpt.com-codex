"""Causal two-anchor overlay benchmark; exact arithmetic, not full ARH."""
from fractions import Fraction as F
from dataclasses import dataclass
from .r9_ledger import exact

@dataclass(frozen=True)
class Outcome:
    relative_wealth: F
    reserve: F
    extra_net: F
    extra_gross: F

def overlay(path, volume, distance, *, point_value=1, cost=0):
    """At first mark open BUY z; at first observed rise >= distance open SELL z.
    At that mark close both. cost is uniform per lot per open or close.
    Compare with HOLD of an unchanged background basket.
    """
    if type(path) is not tuple or not 1<=len(path)<=10000:
        raise ValueError("bounded path")
    exact(*path,volume,distance,point_value,cost)
    if volume<=0 or (F(volume)*100).denominator!=1 or distance<=0 or point_value<=0 or cost<0:
        raise ValueError("domain")
    out=[]
    done=False
    for p in path:
        if done:
            out.append(out[-1])
            continue
        gain=volume*point_value*(p-path[0])
        if p-path[0]>=distance:
            realized=gain-4*volume*cost
            out.append(Outcome(realized,max(0,realized),0,0))
            done=True
        else:
            out.append(Outcome(gain-volume*cost,0,volume,volume))
    return tuple(out)

def threshold(distance,point_value,cost):
    exact(distance,point_value,cost)
    if distance<=0 or point_value<=0 or cost<0:
        raise ValueError("domain")
    return point_value*distance>4*cost
