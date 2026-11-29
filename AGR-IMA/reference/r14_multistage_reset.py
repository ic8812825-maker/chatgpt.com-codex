"""Five sequential non-overlapping overlays; cents and .01 lots, v=1."""
def choose(reserve,k,b,cap=150,c=2):
    if any(type(x) is not int for x in (reserve,k,b,cap,c)) or not (0<=reserve<=1000000 and k>=1 and 1<=b<=50 and 1<=cap<=500 and 0<=c<25): raise ValueError("domain")
    base=300+2*c
    best=None
    for loss in range(base,min(reserve//k,599+c)+1):
        p=0
        hs=[]
        need=0
        for a in range(50,300,50):
            h=min(cap-1,(loss-base+p)//(b+2*c),(599-300-c+p)//(b+2*c))
            if c: h=min(h,(reserve-k*loss+p)//c)
            h=max(0,h)
            hs.append(h)
            need=max(need,c*h-p)
            p+=h*(50-2*c)
        gain=300-2*c+p
        row=(loss,gain,tuple(hs),need)
        if best is None or gain*best[0]>best[1]*loss: best=row
    return best
