"""Exact one-overlay outcome abstraction; cents, hundredths lots, v=1."""
def actions(u,r,dd,gross,cap,limit,*,a=100,b=10,c=2):
    if any(type(x) is not int for x in (u,r,dd,gross,cap,limit,a,b,c)) or not (0<=gross<=cap<=500 and min(r,dd,limit,c)>=0 and 0<b<=300 and 2*c<a<=300):
        raise ValueError("domain")
    return tuple(h for h in range(1,cap-gross+1)
                 if r>=h*(b+2*c) and u+h*(b+c)<=599*h
                 and max(dd+h*(b+2*c),h*(b+2*c))<=limit)

def outcomes(u,r,dd,h,*,a=100,b=10,c=2):
    # Every attainable running maximum before a trailing stop, plus target.
    for m in range(a):
        g=h*(m-b-2*c)
        yield (u-g,r+g,max(0,dd-g,h*(b+c)))
    g=h*(a-2*c)
    yield (u-g,r+g,max(0,dd-g,c*h))

def adverse_rank(u,r,dd,gross,cap,limit,*,a=100,b=10,c=2):
    """Exact maximum consecutive immediate stops in this restricted model."""
    n=0
    while True:
        hs=actions(u,r,dd,gross,cap,limit,a=a,b=b,c=c)
        if not hs: return n,(u,r,dd)
        h=min(hs)
        L=h*(b+2*c)
        u+=L; r-=L; dd+=L
        n+=1

def recovery_impossible_on_all_paths(u,gross,c):
    return u+c*gross>0
