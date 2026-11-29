"""Adaptive return-only regeneration; integer cents and hundredths lots."""
def choose(u,q,gross,cap,reserve,d=100,c=2):
    if any(type(x) is not int for x in (u,q,gross,cap,reserve,d,c)) or not (0<q<=gross<=cap<=500 and reserve>=0 and c>=0 and 0<d<=150):
        raise ValueError("domain")
    if u<=0 or d<=2*c or u+q*d>599*q: return 0
    return max((h for h in range(1,min(q-1,cap-gross)+1)
        if h*(d+2*c)<=reserve
        and u+2*q*d+h*(d+2*c)<=599*q
        and u+q*d+c*h+(q+h)*d<=599*(q+h)
        and u-q*d+c*h+(q-h)*d<=599*(q-h)),default=0)

def successful_step(u,reserve,h,d=100,c=2):
    if h<=0 or d<=2*c or reserve<h*(d+2*c): raise ValueError("unfunded")
    gain=h*(d-2*c)
    return u-gain,reserve+gain

def replay(u,q,gross,cap,reserve,*,d=100,c=2,limit=100):
    if type(limit) is not int or not 0<=limit<=10000: raise ValueError("limit")
    rows=[]
    for _ in range(limit):
        h=choose(u,q,gross,cap,reserve,d,c)
        if not h: break
        u,reserve=successful_step(u,reserve,h,d,c)
        rows.append((h,u,reserve))
    return tuple(rows)
