"""Exact profit-first liquidation funding certificate; cents and .01 lots."""
def bridge(legs,mark,aggregate,reserve,new_q,*,c=2,d=300):
    if type(legs) is not tuple or not 1<=len(legs)<=5 or any(type(l) is not tuple or len(l)!=2 or any(type(x) is not int for x in l) or not l[0] for l in legs): raise ValueError("legs")
    if any(type(x) is not int for x in (mark,aggregate,reserve,new_q,c,d)) or not (reserve>=0 and new_q and c>=0 and 1<=d<=300): raise ValueError("domain")
    net=sum(q for q,e in legs)
    if net*new_q>=0: raise ValueError("reversal")
    gross=sum(abs(q) for q,e in legs)
    proceeds=sum(q*(mark-e)-c*abs(q) for q,e in legs)
    fee=c*abs(new_q)
    gap=max(0,fee-reserve-proceeds)
    return (gap,reserve+proceeds-fee,aggregate+c*gross+fee,fee,(c+d)<=599)

def favorable_distance(legs,mark,aggregate,reserve,new_q,*,c=2,d=300):
    gap,*_=bridge(legs,mark,aggregate,reserve,new_q,c=c,d=d)
    n=abs(sum(q for q,e in legs))
    return (gap+n-1)//n
