"""Exact finite adverse-only distance DP on integer cents and lot hundredths.
v=1, integer c dollars per lot, integer price ticks. No execution certificate.
"""
def solve(u,old,cap,horizon,*,c=2,budget=60000,max_distance=300):
    if any(type(x) is not int for x in (u,old,cap,horizon,c,budget,max_distance)) or not (0<=u<=budget and 1<=old<=cap<=100 and 0<=horizon<=10 and 0<=c and 1<=max_distance<=300 and budget<=60000):
        raise ValueError("domain")
    if u>599*old: raise ValueError("initial BE")
    # State (total distance, current lot hundredths) -> least deficit cents.
    layer={(0,old):(u,())}
    best=(0,u,())
    for _ in range(horizon):
        nxt={}
        for (s,p),(U,path) in layer.items():
            for q in range(1,cap+1):
                fee=c*(p+q)
                dmax=min(max_distance,(min(budget,599*q)-U-fee)//q)
                for d in range(1,dmax+1):
                    V=U+fee+q*d
                    key=(s+d,q)
                    if key not in nxt or V<nxt[key][0]:
                        nxt[key]=(V,path+((q,d,V),))
        layer=nxt
        for (s,q),(U,path) in layer.items():
            if (s,-U)>(best[0],-best[1]): best=(s,U,path)
        if not layer: break
    return best
