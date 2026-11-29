"""Exact finite symmetric price-tree certificate; cents, .01 lots, v=1."""
from fractions import Fraction

def frontier(u,p,d,cap,*,c=2,active=True):
    if any(type(x) is not int for x in (u,p,d,cap,c)) or not (1<=d<=300 and 1<=cap<=500 and abs(p)<=cap and c>=0):
        raise ValueError("domain")
    rows=[]
    for q in range(-cap,cap+1):
        if active and q==0: continue
        fee=c*abs(q-p)
        worst=u+fee+d*abs(q)
        if active and worst>599*abs(q): continue
        rows.append((worst,fee,abs(q),q,u+fee-q*d,u+fee+q*d))
    return tuple(sorted(rows))

def lower_bound(depth,d,*,minimum=1):
    if any(type(x) is not int for x in (depth,d,minimum)) or not (depth>=0 and d>0 and minimum>=0):
        raise ValueError("domain")
    return depth*d*minimum

def weighted_deficit(u,q,up,down,fee=0):
    if min(up,down)<=0 or fee<0: raise ValueError("domain")
    return Fraction(down*(u+fee-q*up)+up*(u+fee+q*down),up+down)
