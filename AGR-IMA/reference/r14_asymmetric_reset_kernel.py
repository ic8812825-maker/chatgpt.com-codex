"""Single-use favorable expansion after reset; cents, lot grid .01, v=1."""
def choose(reserve,k,cap=150,c=2,min_trigger=1,min_stop=1):
    if any(type(x) is not int for x in (reserve,k,cap,c,min_trigger,min_stop)) or not (reserve>=0 and k>=1 and 1<=cap<=500 and 0<=c<150 and 1<=min_stop<=min_trigger<300): raise ValueError("domain")
    # For fixed h, smallest stop and trigger dominate larger ones.
    a,b=min_trigger,min_stop
    best=None
    for h in range(cap):
        loss=300+2*c+h*(b+2*c)
        gain=300-2*c+h*(300-a-2*c)
        if gain<=0 or k*loss>reserve or 300+c+h*(b+2*c)>599: continue
        if c-a+c*h+b*(1+h)>599*(1+h): continue
        row=(a,b,h,loss,gain)
        if best is None or gain*best[3]>best[4]*loss: best=row
    return best

def group(reserve,k,j,loss,gain):
    if any(type(x) is not int for x in (reserve,k,j,loss,gain)) or min(reserve,k,j)<0 or min(loss,gain)<=0: raise ValueError("domain")
    return reserve>=k*loss,j*gain-k*loss,reserve+j*gain-k*loss
