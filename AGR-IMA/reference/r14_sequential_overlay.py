"""Two causal first-hit stages, exact cents and hundredths lots, v=1."""
def solve(u,q,gross,cap,credit,a,b,*,c=2):
    if any(type(z) is not int for z in (u,q,gross,cap,credit,a,b,c)) or not (0<q<=gross<=cap<=500 and 0<=u<=599*q and min(credit,c)>=0 and a>0 and b>0 and a+b<=300):
        raise ValueError("domain")
    room=cap-gross
    def second(w,h):
        rows=[]
        for j in range(-room+abs(h),room-abs(h)+1):
            n=q+h+j
            turnover=abs(h)+abs(j)
            if not n or 2*c*turnover>credit: continue
            worst=w+c*abs(j)+b*abs(n)
            exit_u=worst+c*turnover
            if worst>599*abs(n) or exit_u>599*q: continue
            # Credit covers fees only; realized loss funding is not certified.
            rows.append((exit_u,abs(j),j,n,worst))
        return min(rows) if rows else None
    rows=[]
    for h in range(-room,room+1):
        n=q+h
        if not n or u+c*abs(h)+a*abs(n)>599*abs(n): continue
        up=second(u+c*abs(h)+a*n,h)
        down=second(u+c*abs(h)-a*n,h)
        if up is not None and down is not None:
            rows.append((max(up[0],down[0]),abs(h),h,n,up,down))
    return min(rows) if rows else None
