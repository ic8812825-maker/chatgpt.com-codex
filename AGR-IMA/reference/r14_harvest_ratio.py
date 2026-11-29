"""Exact restricted ratio frontier; cents and hundredths lots."""
from fractions import Fraction as F
from .r14_joint_regeneration import audit

def optimize(b,cap=60,*,c=2):
    if any(type(z) is not int for z in (b,cap,c)) or not (1<=b<=298 and 2<=cap<=500 and c>=0):
        raise ValueError("domain")
    x=299-b
    best=None
    for q in range(1,cap):
        for h in range(1,cap-q+1):
            z=audit(F(q,100),F(h,100),F(1,100),0,x=x,a=x,b=b,c=c)
            if not z["certified"]: continue
            ratio=z["good"]/(-z["bad"])
            if best is None or ratio>best["ratio"]:
                k=-(-ratio.numerator//ratio.denominator)-1
                best=dict(q=F(q,100),h=F(h,100),n=F(1,100),x=x,b=b,ratio=ratio,k=k,
                          **audit(F(q,100),F(h,100),F(1,100),k,x=x,a=x,b=b,c=c))
    return best
