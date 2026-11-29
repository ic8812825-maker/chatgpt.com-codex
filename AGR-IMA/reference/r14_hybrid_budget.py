"""Conditional harvest/reset block budget; exact arithmetic, not execution."""
from fractions import Fraction as F
from .r9_ledger import exact
from .r14_protected_harvest import certify

def audit(q,h,a,b,x,k,j,credit,*,d=300,v=1,c=0,t=0,tick=1):
    exact(credit)
    if credit<0 or type(j) is not int or j<1:
        raise ValueError("credit or unreachable always-rearm failure bound")
    z=certify(q,h,a,b,x,k,j,d=d,v=v,c=c,t=t,tick=tick)
    # Fresh baseline epoch at each block, actual flat liquidation.
    # Prior profits or initial earmark fund costs and losses.
    g,f,L=z["gain"],z["failure"],z["baseline"]
    required=z["sufficient_credit"]
    minimum_successes=max(0,int((j*f+L)//g)+1)
    return dict(z,minimum_successes=minimum_successes,
                credit_ok=credit>=required,
                conditional_positive=z["active_safe"] and credit>=required and z["drift"]>0)

def recovery_blocks(deficit,drift):
    exact(deficit,drift)
    if deficit<0 or drift<=0: raise ValueError("domain")
    return -(-F(deficit)//F(drift))
