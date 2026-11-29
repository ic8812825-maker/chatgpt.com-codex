"""Conditional recurrent wall cycle with bounded outward excursions."""
from fractions import Fraction as F
from dataclasses import dataclass
from .r9_ledger import exact

@dataclass(frozen=True)
class Certificate:
    gain: F
    worst_own_be: F
    peak_drawdown_bound: F
    minimum_checkpoint_wealth: F

def certify(q,width,excursion,*,v=1,c=0,ticket=0,tick=1,drawdown_cap=None):
    exact(q,width,excursion,v,c,ticket,tick)
    if q<=0 or (F(q)*100).denominator!=1 or min(width,v,tick)<=0 or min(excursion,c,ticket)<0 or width%tick or excursion%tick:
        raise ValueError("domain")
    fee=q*c+ticket
    gain=q*v*width-2*fee
    be=F(fee)/(q*v)+excursion
    dd=q*v*(width+excursion)
    if gain<=0 or -(-be//tick)*tick>=600:
        raise ValueError("no recurrent certificate")
    if drawdown_cap is not None:
        exact(drawdown_cap)
        if dd>drawdown_cap:
            raise ValueError("drawdown cap")
    return Certificate(gain,be,dd,q*v*excursion)
