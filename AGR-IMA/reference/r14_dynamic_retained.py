"""Two-stage close-only control on a monotone adverse path, cents/.01 lots."""
def frontier():
    best=None
    for x in range(34):
        n=34-x
        r=80-2*x
        for t in range(1,300):
            u=9920+2*x+n*t
            if r<0 or u>=600*n: continue
            for y in range(5):
                for z in range(30):
                    for w in range(26):
                        f=2*(y+z+w)
                        N=n+y+z+w
                        V=u+f
                        R=r+y*(100+t)+z*(t-100)+w*(t-300)-f
                        E=V+N*(300-t)
                        if R<0 or E>=600*N: continue
                        row=(E,x,t,y,z,w,N,V,R)
                        if best is None or row<best: best=row
    return best

def relaxed_lower_bound(u=9920,d=300):
    if type(u) is not int or type(d) is not int or u<=0 or d<0: raise ValueError("domain")
    for _ in range(d):
        # strict BE at the end of each tick, not merely at its start
        u+=u//599+1
    return u
