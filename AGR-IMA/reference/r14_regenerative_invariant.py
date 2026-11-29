"""Turnover lower bound and conditional retained-pair wall cycle."""
from fractions import Fraction as F
from .r9_ledger import exact

def turnover(n,q,g0,gmax,*,c=0):
    exact(q,g0,gmax,c)
    q,g0,gmax,c=map(F,(q,g0,gmax,c))
    if type(n) is not int or n<0 or q<=0 or not q<=g0<=gmax or c<0: raise ValueError("domain")
    total=2*n*q
    return dict(turnover_min=total,opens_min=max(F(0),(total-g0)/2),
                closes_min=max(F(0),(total+g0-gmax)/2),cost_min=c*total)

def wall(q,h,*,d=300,v=1,c=2,t=0,tick=1):
    exact(q,h,d,v,c,t,tick)
    q,h,d,v,c,t,tick=map(F,(q,h,d,v,c,t,tick))
    if min(q,h,d,v,tick)<=0 or min(c,t)<0 or 2*h+q>5 or any((z*100).denominator!=1 for z in (q,h)) or d%tick: raise ValueError("domain")
    f=c*q+t
    setup=2*(c*h+t)+f
    gain=v*q*d-2*f
    B=(-(-F(600)//tick)-1)*tick
    return dict(gross=2*h+q,net=q,setup=setup,gain=gain,
                initial_be=setup/(v*q),safe_active=setup<=v*q*B and gain>=0,
                next_open_funded=v*q*d>=2*f,exit_cost=2*(c*h+t)+f,
                peak_drawdown_bound=v*q*d+2*f,
                positions=3)
