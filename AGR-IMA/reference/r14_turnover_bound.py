"""Exact lower bounds for adverse segments and mandatory net reversal."""
from fractions import Fraction as F
from .r9_ledger import exact

def reversal_turnover(before,after):
    exact(before,after)
    if before*after>=0 or any((F(x)*100).denominator!=1 for x in (before,after)):
        raise ValueError("opposite nonzero grid nets required")
    return abs(before-after)

def adverse_bound(nets,distances,*,v=1,c=0):
    """n segments and n reversals; nets includes final checkpoint.
    Fixed net per segment, same-mark reversal, linear cost per traded lot.
    """
    if type(nets) is not tuple or type(distances) is not tuple or not 1<=len(distances)<=100000 or len(nets)!=len(distances)+1:
        raise ValueError("bounded tuple domain")
    exact(v,c,*nets,*distances)
    if v<=0 or c<0 or any(d<=0 for d in distances):
        raise ValueError("domain")
    return sum(v*abs(a)*d+c*reversal_turnover(a,b) for a,b,d in zip(nets,nets[1:],distances))

def uniform_bound(n,distance,*,v=1,c=0,min_net=F(1,100)):
    exact(n,distance,v,c,min_net)
    if type(n) is not int or n<0 or min(distance,v,min_net)<=0 or c<0 or (F(min_net)*100).denominator!=1:
        raise ValueError("domain")
    return n*min_net*(v*distance+2*c)
