"""Neutral overlay trial; integer cents, hundredths lots, exact fills."""
def frontier(u,reserve,gross,cap,*,a=100,b=10,c=2,k=6,peak=6000):
    if any(type(x) is not int for x in (u,reserve,gross,cap,a,b,c,k,peak)) or not (0<=gross<=cap<=500 and min(reserve,c,k,peak)>=0 and a>2*c and b>0):
        raise ValueError("domain")
    rows=[]
    for h in range(1,cap-gross+1):
        gain=h*(a-2*c)
        loss=h*(b+2*c)
        # Fixed stop, exact integer ticks, liquidation at first boundary.
        dd=h*(a-1+b+c)
        if u+k*loss+h*(b+c)>599*h or reserve<(k+1)*loss or dd>peak: continue
        if gain<=k*loss: continue
        rows.append((gain-k*loss,h,gain,loss,dd))
    return tuple(sorted(rows,reverse=True))

def group(u,reserve,row,k):
    drift,h,gain,loss,dd=row
    if reserve<(k+1)*loss or drift!=gain-k*loss or drift<=0:
        raise ValueError("funding")
    return u-drift,reserve+drift

def minimum_target(b,c,k):
    if any(type(x) is not int or x<0 for x in (b,c,k)): raise ValueError("domain")
    return k*(b+2*c)+2*c+1
