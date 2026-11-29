"""Conservative group-boundary controller; cents, hundredths lots, v=1."""
def choose(u,r,dd,gross,cap,limit,*,a=100,b=10,c=2,k=6):
    if any(type(x) is not int for x in (u,r,dd,gross,cap,limit,a,b,c,k)) or not (0<=gross<=cap<=500 and min(r,dd,limit,c,k)>=0 and 0<b<=300 and 2*c<a<=300): raise ValueError("domain")
    rows=[]
    for h in range(1,cap-gross+1):
        L=h*(b+2*c); G=h*(a-2*c); drift=G-k*L
        bound=max(dd,L)+(k+1)*L
        if drift<=0 or r<(k+1)*L or u+k*L+h*(b+c)>599*h or bound>limit: continue
        next_dd=max(0,dd-drift,L-drift,c*h)
        rows.append((drift,h,L,G,bound,next_dd))
    return max(rows,default=None)

def replay(u,r,dd,gross,cap,limit,*,steps=100,**kwargs):
    if type(steps) is not int or not 0<=steps<=10000: raise ValueError("steps")
    c=kwargs.get("c",2)
    rows=[]
    for _ in range(steps):
        if u+c*gross<=0: break
        row=choose(u,r,dd,gross,cap,limit,**kwargs)
        if row is None: break
        drift,h,L,G,bound,dd=row
        u-=drift; r+=drift
        rows.append((h,u,r,dd,bound))
    return tuple(rows)
