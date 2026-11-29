"""Two-stage causal endpoint optimization; cents, hundredths lots, v=1."""
def solve(u,q,gross,cap,credit,a,b,*,c=2):
    if any(type(z) is not int for z in (u,q,gross,cap,credit,a,b,c)) or not (0<q<=gross<=cap<=500 and 0<=u<=599*q and min(credit,c)>=0 and a>0 and b>0 and a+b<=300):
        raise ValueError("domain")
    room=cap-gross
    def second(h,s):
        n=q+h
        rows=[]
        for j in range(-room+abs(h),room-abs(h)+1):
            m=n+j
            fee=c*(abs(h)+abs(j))
            w=u+c*abs(h)+s*a*n+c*abs(j)
            if not m or w+b*abs(m)>599*abs(m): continue
            need=fee
            worst=w+b*abs(m)+fee
            for t in (-1,1):
                p1=-h*(s*a+t*b)-c*abs(h)
                p2=-j*t*b-c*abs(j)
                # Close positive net receipts first. No original-leg receipts.
                need=max(need,fee-p1-p2)
            if need<=credit and worst<=599*q:
                rows.append((worst,need,abs(j),j,m))
        return min(rows) if rows else None
    rows=[]
    for h in range(-room,room+1):
        n=q+h
        if not n or u+c*abs(h)+a*abs(n)>599*abs(n): continue
        up,down=second(h,1),second(h,-1)
        if up is not None and down is not None:
            rows.append((max(up[0],down[0]),abs(h),h,up,down))
    return min(rows) if rows else None
