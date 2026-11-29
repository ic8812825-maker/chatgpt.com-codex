"""Conditional infinite active-to-active wall reversal certificate."""
from fractions import Fraction as F
from dataclasses import dataclass
from .r9_ledger import exact

@dataclass(frozen=True)
class Certificate:
    gain: F
    bootstrap_credit: F
    drawdown: F
    own_be: F

def certify(q, width, *, v=1, c=0, ticket=0, tick=1):
    """Absolute corridor, alternating wall hits, exact full fills, F2.
    Checkpoint is one freshly opened inward leg; liquidation estimate zero.
    Close at opposite wall then reopen inward, with no intervening price move.
    Bootstrap credit is for the first close/reopen, not initial opening.
    """
    exact(q,width,v,c,ticket,tick)
    if q<=0 or (F(q)*100).denominator!=1 or min(width,v,tick)<=0 or min(c,ticket)<0 or width%tick:
        raise ValueError("domain")
    fee=q*c+ticket
    gain=q*v*width-2*fee
    be=F(fee)/(q*v)
    if gain<=0 or -(-be//tick)*tick>=600:
        raise ValueError("no positive recurrent certificate")
    return Certificate(gain,F(0),q*v*width if q*v*width>=2*fee else 2*fee,be)

def recovery_cycles(deficit,gain):
    exact(deficit,gain)
    if deficit<0 or gain<=0:
        raise ValueError("domain")
    return -(-F(deficit)//gain)
