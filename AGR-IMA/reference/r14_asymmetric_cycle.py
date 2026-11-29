"""Conditional asymmetric retained-entry cycle, exact linear accounting."""
from fractions import Fraction as F
from .r9_ledger import exact

def certify(q,h,*,d=300,v=1,c=2,t=0,tick=1):
    exact(q,h,d,v,c,t,tick)
    q,h,d,v,c,t,tick=map(F,(q,h,d,v,c,t,tick))
    if not 0<q<h or 2*h+q>5 or min(d,v,tick)<=0 or min(c,t)<0 or d%tick or any((z*100).denominator!=1 for z in (q,h)):
        raise ValueError("domain")
    setup=c*(2*h+q)+2*t
    fee=2*c*q+t
    gain=2*v*q*d-2*fee
    B=(-(-F(600)//tick)-1)*tick
    return dict(setup=setup,gain=gain,turnover=4*q,gross_high=2*h+q,
                gross_low=2*h-q,be=setup/(v*q),
                safe=setup<=v*q*B and v*q*d>=fee,
                initial_credit=setup,close_receipt=2*v*q*d-fee,
                next_open_fee=fee,exit_high=c*(2*h+q)+3*t,
                exit_low=c*(2*h-q)+2*t)
