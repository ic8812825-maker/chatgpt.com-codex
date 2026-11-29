"""Delayed single-ticket defense and endpoint reversal; cents, lot units."""
def frontier(c,cap):
    if type(c) is not int or c not in (0,2,4) or type(cap) is not int or cap<149:
        raise ValueError("parameters")
    rows=[]
    for t in range(301):
        pre=16851+35*t
        if pre>=600*35: continue
        for h in range(1,cap-149+1):
            q=35+h
            r=249-c*h
            u=pre+c*h+(300-t)*q
            if r<0 or u>=600*q: continue
            j=(u+7*c+600*(q+7))//(600-c)+1
            n=j-q-7
            g=149+h-7+j
            need=c*(7+j)
            rows.append((u,t,h,q,r,j,n,g,need,max(0,need-r)))
    return tuple(sorted(rows))

def best_joint(c,cap):
    return min((z for z in frontier(c,cap) if z[7]<=cap),key=lambda z:(z[9],z[0],z[7]),default=None)
