"""Two-leg action frontier, integer cents and hundredths lots, v=1."""
def frontier(u,q,loss,credit,budget,d,*,cap=100,c=2):
    if any(type(z) is not int for z in (u,q,loss,credit,budget,d,cap,c)) or not (0<q<=cap<=500 and min(loss,credit,budget,c)>=0 and 1<=d<=300):
        raise ValueError("domain")
    if u>599*q: return ()
    rows=[]
    for z in range(q):
        for h in range(min(cap-q+z,q-z-1)+1):
            n=q-z-h
            fee=c*(z+h)
            need=z*loss+fee
            extra=fee+n*d
            if need>credit or extra>budget or u+extra>599*n: continue
            rows.append(dict(close=z,hedge=h,net=n,gross=q-z+h,fee=fee,need=need,extra=extra))
    return tuple(rows)

def choose(*args,**kwargs):
    rows=frontier(*args,**kwargs)
    return min(rows,key=lambda z:(z["extra"],z["need"],z["gross"])) if rows else None
