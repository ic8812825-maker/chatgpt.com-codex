"""Exact funding bridge, cents and hundredths lots, v=1."""
def bridge(legs,mark,reserve,u,new_q=1,c=2,limit=300):
    if not isinstance(legs,tuple) or not legs or any(type(q) is not int or type(p) is not int or q==0 for q,p in legs): raise ValueError("legs")
    if any(type(x) is not int for x in (mark,reserve,u,new_q,c,limit)) or min(reserve,c,limit)<0 or new_q<=0 or limit>300: raise ValueError("domain")
    net=sum(q for q,p in legs)
    if not net: return None
    sign=1 if net>0 else -1
    gross=sum(abs(q) for q,p in legs)
    for d in range(limit+1):
        price=mark+sign*d
        receipts=tuple(q*(price-p)-c*abs(q) for q,p in legs)
        need=max(0,c*new_q-sum(receipts))
        if need<=reserve:
            return d,price,need,u-abs(net)*d+c*(gross+new_q),reserve+sum(receipts)-c*new_q
    return None

def gap_after_close(gap,close_receipt):
    # Earmark and remaining signed funding requirement change equally.
    return gap
