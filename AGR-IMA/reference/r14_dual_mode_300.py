"""Restricted exact 300-point adverse benchmark; cents and .01 lots, v=1."""
def actions(u,reserve,dd,gross,cap,limit,*,d=300,c=2):
    if any(type(x) is not int for x in (u,reserve,dd,gross,cap,limit,d,c)) or not (0<=gross<=cap<=500 and min(reserve,dd,limit,c)>=0 and d==300):
        raise ValueError("domain")
    return tuple(h for h in range(1,cap-gross+1)
                 if u+(d+c)*h<=599*h and (d+2*c)*h<=reserve
                 and dd+(d+2*c)*h<=limit and (2*d-1+2*c)*h<=limit)

def adverse(u,reserve,dd,gross,cap,limit,*,c=2,steps=1000):
    if type(steps) is not int or not 0<=steps<=10000: raise ValueError("steps")
    rows=[]
    for _ in range(steps):
        hs=actions(u,reserve,dd,gross,cap,limit,c=c)
        if not hs: return "NO_ACTIVE_ACTION",tuple(rows)
        h=min(hs)
        loss=(300+2*c)*h
        u+=loss; reserve-=loss; dd+=loss
        rows.append((h,u,reserve,dd))
    return "HORIZON",tuple(rows)

def reset_rank(reserve,dd,limit,*,c=2):
    if any(type(x) is not int for x in (reserve,dd,limit,c)) or min(reserve,dd,limit,c)<0: raise ValueError("domain")
    if 300+c>599 or 599+2*c>limit: return 0
    return max(0,min(reserve,limit-dd)//(300+2*c))
