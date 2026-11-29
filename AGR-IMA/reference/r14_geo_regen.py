"""Conditional two-leg regeneration, exact rational endpoint benchmark."""
from fractions import Fraction as F
from dataclasses import dataclass
from .r9_ledger import exact

@dataclass(frozen=True)
class Certificate:
    gain: F
    worst_own_be: F
    gross: F
    reserve_needed: F

def certify(main,hedge,rise,fall,*,v=1,c=0,ticket=0,tick=1):
    """Flat -> BUY M -> rise S -> SELL H -> fall D -> flat.
    Monotone segments, full fills, zero liquidation estimate, no carry.
    F2 credit for entry fees and any loss at liquidation.
    """
    exact(main,hedge,rise,fall,v,c,ticket,tick)
    if not 0<hedge<main or min(rise,fall,v,tick)<=0 or min(c,ticket)<0 or any((F(x)*100).denominator!=1 for x in (main,hedge)) or rise%tick or fall%tick:
        raise ValueError("domain")
    q=main-hedge
    fm=c*main+ticket
    fh=c*hedge+ticket
    gross_gain=v*(main*rise-q*fall)
    gain=gross_gain-2*(fm+fh)
    be=max(F(fm)/(v*main),F(max(0,fm+fh-v*main*rise+v*q*fall))/(v*q))
    if gain<=0 or -(-be//tick)*tick>=600:
        raise ValueError("no positive certificate")
    # Hedge closes first, then main; opening fees need eligible prior credit.
    reserve=fm+fh
    return Certificate(gain,be,main+hedge,reserve)
