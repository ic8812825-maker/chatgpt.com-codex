"""Conditional renewal certificate with explicit prefix credit and recovery."""
from fractions import Fraction as F
from .r9_ledger import exact
from .r14_retention_cycle import certify

def audit(q,h,n,k,*,x=150,a=50,b=10,D=300,v=1,c=2,t=0,tick=1):
    if type(k) is not int or k<0: raise ValueError("k")
    z=certify(q,h,n,x=x,a=a,b=b,D=D,v=v,c=c,t=t,tick=tick)
    q,h,n,x,a,b,D,v,c,t,tick=map(F,(q,h,n,x,a,b,D,v,c,t,tick))
    # Successful first-hit branch can visit b-tick before take profit.
    good_be=max(z["good_be"],(c*q+t+v*q*x+c*h+t+v*(q+h)*(b-tick))/(v*(q+h)))
    B=(-(-F(600)//tick)-1)*tick
    loss=-z["bad"]
    drift=z["good"]-k*loss
    credit=max(k*loss+z["good_credit"],k*loss)
    # Conservative equity drawdown from any within-group peak:
    # total absolute price PnL is not bounded by path variation, but
    # each constant-exposure segment has bounded endpoint range.
    # No peak drawdown certificate is asserted here.
    return dict(**z,corrected_good_be=good_be,group_gain=drift,
                bootstrap=credit,certified=max(good_be,z["bad_be"])<=B and drift>0)

def recovery(deficit,z):
    exact(deficit)
    if deficit<0 or not z["certified"]: raise ValueError("uncertified")
    return -(-F(deficit)//z["group_gain"])
