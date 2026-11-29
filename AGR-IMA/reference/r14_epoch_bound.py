"""Exact single-leg epoch restart benchmark; not an execution certificate."""
from fractions import Fraction as F
from dataclasses import dataclass
from .r9_ledger import exact

@dataclass(frozen=True)
class Result:
    net: F
    own_be: F
    block_loss: F
    max_blocks: int

def optimize(budget, distance=300, *, v=1, c=0, ticket=0, tick=1, net_cap=1):
    exact(budget,distance,v,c,ticket,tick,net_cap)
    if min(distance,v,tick,net_cap)<=0 or min(budget,c,ticket)<0 or distance%tick:
        raise ValueError("domain")
    B=(-(-F(600)//tick)-1)*tick
    a=v*(B-distance)-c
    if a<0 or (a==0 and ticket>0):
        raise ValueError("BE infeasible")
    units=max(1,-(-100*ticket//a)) if a>0 else 1
    q=F(units,100)
    if q>net_cap:
        raise ValueError("net cap")
    fee=c*q+ticket
    loss=v*q*distance+2*fee
    return Result(q,distance+fee/(v*q),loss,int(budget//loss))

def funded_blocks(result,credit,mode):
    exact(credit)
    if credit<0 or mode not in ("CURRENT","PRIOR","INITIAL"):
        raise ValueError("domain")
    # Single adverse leg has no realized profit. Every restart consumes
    # the loss plus closing and next opening fees from eligible credit.
    return 0 if mode=="CURRENT" else min(result.max_blocks,int(credit//result.block_loss))
