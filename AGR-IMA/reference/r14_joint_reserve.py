"""Minimum earmark for positive returns in both branches. Integer cents/lots."""
def solve(u,q,gross,cap,a,b,*,c=2):
    if any(type(z) is not int for z in (u,q,gross,cap,a,b,c)) or not (0<q<=gross<=cap<=500 and 0<=u<=599*q and c>=0 and a==b and 0<a<=150):
        raise ValueError("domain")
    room=cap-gross
    best=None
    for h in range(-room,room+1):
        n=q+h
        if not n or u+c*abs(h)+a*abs(n)>599*abs(n): continue
        branches=[]
        for s in (1,-1):
            opts=[]
            for j in range(-room+abs(h),room-abs(h)+1):
                m=n+j
                f=c*(abs(h)+abs(j))
                w=u+c*abs(h)+s*a*n+c*abs(j)
                worst=w+b*abs(m)+f
                gain=s*j*b-2*f
                if not m or w+b*abs(m)>599*abs(m) or worst>599*q or gain<=0: continue
                need=max(f,*(2*f+h*(s*a+t*b)+j*t*b for t in (-1,1)))
                opts.append((need,worst,gain,j,m))
            branches.append(opts)
        if not all(branches): continue
        # Minimize maximum reserve first, then maximum deficit, then maximize
        # minimum return gain. Independent branches permit threshold filtering.
        reserve=max(min(z[0] for z in branch) for branch in branches)
        eligible=[[z for z in branch if z[0]<=reserve] for branch in branches]
        worst=max(min(z[1] for z in branch) for branch in eligible)
        selected=[min((z for z in branch if z[1]<=worst),key=lambda z:(-z[2],z[3])) for branch in eligible]
        x,y=selected
        key=(reserve,worst,-min(x[2],y[2]),abs(h),h,x[3],y[3])
        if best is None or key<best[0]: best=(key,x,y)
    return best
