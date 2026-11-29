"""Conditional return harvest, cents and hundredths of lots."""
def choose(u,q=36,a=100,c=2,available=67):
    if min(q,a,available)<=0 or c<0 or a<=2*c or u>=600*q: raise ValueError("domain")
    return max((h for h in range(1,min(q-1,available)+1)
                if u-h*(a-c)<600*(q-h)),default=0)

def replay(u=16849,r=51,q=36,a=100,c=2,gross=150,limit=100):
    rows=[]
    for _ in range(limit):
        if u+c*gross<=0: break
        h=choose(u,q,a,c)
        if not h: break
        gain=h*(a-2*c)
        u-=gain; r+=gain
        rows.append((h,u,r))
    return tuple(rows)
