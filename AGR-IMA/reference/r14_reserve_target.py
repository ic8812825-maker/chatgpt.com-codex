"""Reserve-target frontier; integer cents and hundredths of lots, v=1."""
from .r14_joint_liquidation import frontier

def target(legs,mark,own,aggregate,reserve,k,*,cap=150,c=2,d=300,new=1,loss_cap=None):
    if type(k) is not int or k<0 or type(aggregate) is not int or (loss_cap is not None and (type(loss_cap) is not int or loss_cap<0)): raise ValueError("domain")
    # The inherited frontier filters on OWN recovery as well; this is a
    # conservative restriction when the two bases differ.
    rows=frontier(legs,mark,own,reserve,cap=cap,c=c,d=d,new=new)
    block=new*(d+2*c)
    out=[]
    for w,h,n,g,u,r,terminal,remaining in rows:
        agg=terminal+aggregate-own
        if agg>0 or remaining<k*block or (loss_cap is not None and w+aggregate-own>loss_cap): continue
        out.append((w,h,n,g,agg,remaining,remaining//block))
    return tuple(out)

def adverse_rank(reserve,dd,limit,*,q=1,c=2,d=300):
    if any(type(x) is not int for x in (reserve,dd,limit,q,c,d)) or not (reserve>=0 and 0<=dd<=limit and q>0 and c>=0 and 1<=d<=300): raise ValueError("domain")
    loss=q*(d+2*c)
    # First-hit integer grid, exact flat-to-flat reversal. Intrablock
    # peak-to-trough includes favorable d-1 before adverse wall.
    peak=q*(2*d-1+c)
    if c+d>599 or peak>limit: return 0
    return min(reserve//loss,(limit-dd)//loss)
