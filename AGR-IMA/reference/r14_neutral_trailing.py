"""Conditional neutral trailing stages; integer cents and .01 lots."""
def frontier(u,reserve,gross,cap,targets,*,b=10,c=2,k=6,peak=6000):
    if type(targets) is not tuple or not targets or len(targets)>300: raise ValueError("targets")
    if any(type(x) is not int for x in (u,reserve,gross,cap,b,c,k,peak,*targets)) or not (0<=gross<=cap<=500 and min(reserve,c,k,peak)>=0 and b>0 and all(a>2*c for a in targets) and sum(targets)<=300): raise ValueError("domain")
    rows=[]
    for h in range(1,cap-gross+1):
        loss=h*(b+2*c)
        gain=h*(sum(targets)-2*c*len(targets))
        dd=h*(b+(2 if len(targets)==1 else 3)*c)
        if u+k*loss+h*(b+c)>599*h or reserve<(k+1)*loss or dd>peak or gain<=k*loss: continue
        rows.append((gain-k*loss,h,gain,loss,dd))
    return tuple(sorted(rows,reverse=True))

def stop_pnl(h,m,b,c=2):
    if any(type(x) is not int for x in (h,m,b,c)) or min(h,m,c)<0 or b<=0: raise ValueError("domain")
    return h*(m-b-2*c)

def group_peak_bound(row,k):
    drift,h,gain,loss,dd=row
    if type(k) is not int or k<0 or drift!=gain-k*loss or drift<=0: raise ValueError("group")
    return 2*dd+k*loss
