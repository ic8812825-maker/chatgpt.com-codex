"""Exact simultaneous overlay endpoint frontier, cents and hundredths lots."""
def frontier(u,q,gross,cap,credit,up,down,*,c=2):
    if any(type(z) is not int for z in (u,q,gross,cap,credit,up,down,c)) or not (0<q<=gross<=cap<=500 and min(credit,c)>=0 and 1<=up<=300 and 1<=down<=300):
        raise ValueError("domain")
    if u>599*q: return ()
    rows=[]
    for s in range(cap-gross+1):
        for b in range(cap-gross-s+1):
            n=q+s-b
            fee=c*(s+b)
            if n==0 or fee>credit: continue
            a=u+fee+n*up
            d=u+fee-n*down
            worst=max(a,d)
            if worst>599*abs(n): continue
            rows.append((worst,fee,s+b,s,b,n,a,d))
    return tuple(rows)

def choose(*args,**kwargs):
    rows=frontier(*args,**kwargs)
    return min(rows) if rows else None
