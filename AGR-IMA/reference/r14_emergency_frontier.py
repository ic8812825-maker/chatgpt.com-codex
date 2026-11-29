"""Restricted emergency frontier: one BUY, fixed walls, exact fills, cents."""
def frontier(q,x,entry,u,reserve,dd,peak,*,c=2,cap=150):
    if any(type(v) is not int for v in (q,x,entry,u,reserve,dd,peak,c,cap)) or not (1<=q<=cap<=500 and -300<x<300 and min(reserve,dd,peak,c)>=0): raise ValueError("domain")
    rows=[]
    for n in range(-cap,q+1):
        closed=q if n<=0 else q-n
        opened=max(0,-n)
        fee=c*(closed+opened)
        cash_loss=closed*(entry-x)+fee
        d=300+x if n>0 else 300-x if n<0 else 0
        terminal_loss=n*(entry+300+c) if n>0 else opened*(d+c)
        need=max(0,cash_loss,cash_loss+terminal_loss)
        worst=fee+abs(n)*(d+c)
        own=c*opened if n<0 else u+fee
        if need>reserve or dd+worst>peak: continue
        if n and own+abs(n)*d>599*abs(n): continue
        rows.append((worst,need,n,fee,own if n else None))
    return tuple(sorted(rows))

def select(*args,active=True,**kwargs):
    return next((row for row in frontier(*args,**kwargs) if not active or row[2]),None)
