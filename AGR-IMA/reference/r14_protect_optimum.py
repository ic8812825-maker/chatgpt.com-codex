"""Exact analytic optimum of the U7D block drift ratio on a bounded grid."""
from fractions import Fraction as F
from .r9_ledger import exact

def optimum(max_main, *, v=1,c=0,t=0):
    exact(max_main,v,c,t)
    if max_main<F(2,100) or (F(max_main)*100).denominator!=1 or v<=0 or min(c,t)<0:
        raise ValueError("domain")
    m=F(max_main)
    h=m-F(1,100)
    s,b=299,1
    gain=v*(h*s-(m-h)*b)-2*c*(m+h)-4*t
    loss=v*m*b+2*c*m+2*t
    if gain<=0:
        return None
    return (m,h,s,b,gain,loss,int(gain//loss),int(-(-gain//loss)-1))

def boundary(m,h,s,k,*,v=1,c=0,t=0):
    exact(m,h,s,k,v,c,t)
    if not 0<h<m or not 0<s<300 or type(k) is not int or k<0 or v<=0 or min(c,t)<0:
        raise ValueError("domain")
    return F(v*h*s-2*c*((k+1)*m+h)-(2*k+4)*t)/(v*((k+1)*m-h))
