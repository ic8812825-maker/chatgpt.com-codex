"""Relaxed two-wall minimax; cents, hundredths lots, integer points, v=1."""
def solve(u,p,a,b,cap,*,c=2):
    if any(type(x) is not int for x in (u,p,a,b,cap,c)) or not (u>=0 and 0<abs(p)<=cap<=500 and 1<=a<=300 and 1<=b<=300 and c>=0):
        raise ValueError("domain")
    if u>599*abs(p): raise ValueError("initial BE")
    rows=[]
    for q in range(-cap,cap+1):
        if q==0: continue
        fee=c*abs(q-p)
        up=u+fee-q*a
        down=u+fee+q*b
        worst=max(up,down)
        if worst<=599*abs(q):
            rows.append((worst,fee,abs(q),q,up,down))
    return min(rows) if rows else None

def lower_bound(u,a,b):
    """Path-independent lower bound even with arbitrary signed net."""
    if min(a,b)<=0: raise ValueError("walls")
    return u
