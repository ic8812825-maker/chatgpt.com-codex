"""Exact bounded preparation frontier for BUY 1 / SELL .50 at common entry.
Zero costs, full same-mark fills, no reversal certificate.
"""
from dataclasses import dataclass
from fractions import Fraction as F

@dataclass(frozen=True)
class Candidate:
    distance: int
    closed_buy: F
    reserve: F
    net: F
    deficit: F
    boundary_deficit: F
    boundary_be: F

def candidates():
    """All 300 x 51 choices: harvest entire hedge, close 0..0.50 BUY.
    Reserve is realized profit not yet allocated, never additional wealth.
    """
    for d in range(1,301):
        for n in range(51):
            x=F(n,100)
            q=1-x
            u=F(d,2)
            reserve=d*(F(1,2)-x)
            end=u+q*(300-d)
            yield Candidate(d,x,reserve,q,u,end,end/q)

def frontier_at(distance):
    if type(distance) is not int or not 1<=distance<=300:
        raise ValueError("distance")
    # At fixed distance, reserve and adverse loss trade off monotonically.
    # At 300 all boundary losses equal; retain all for differing net/BE.
    return tuple(c for c in candidates() if c.distance==distance)

def best_for_reserve(minimum):
    if type(minimum) not in (int,F) or minimum<0:
        raise ValueError("exact nonnegative reserve")
    # Minimize boundary deficit, then boundary net, then earliest preparation.
    return min((c for c in candidates() if c.reserve>=minimum),
               key=lambda c:(c.boundary_deficit,c.net,c.distance),default=None)
