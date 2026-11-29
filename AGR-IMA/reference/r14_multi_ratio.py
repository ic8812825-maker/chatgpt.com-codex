"""Exact fixed allocation for three exogenous first-hit opportunities.
Units: cents, hundredths lots, integer points; v=1, linear fees.
"""
def optimize(q=1,cap=60,credit=601,c=2,work=1000000):
    if any(type(z) is not int for z in (q,cap,credit,c,work)) or not (1<=q<cap<=100 and credit>=0 and c>=0 and work>0):
        raise ValueError("domain")
    a=(80,160,240)
    b=5
    if a[0]<=2*c: raise ValueError("nonpositive gain")
    baseline=q*(300+2*c)
    allowance=min(credit-baseline,q*(599-300-c))
    if allowance<0: return None
    f=b+2*c
    m=min(cap-q,allowance//f)
    best=None
    count=0
    for i in range(m+1):
        for j in range(min(m,allowance//f-i)+1):
            for k in range(min(m,allowance//f-i-j)+1):
                count+=1
                if count>work: raise RuntimeError("INCOMPLETE_RESOURCE_BOUND")
                hs=(i,j,k)
                loss=f*sum(hs)
                gain=min(h*(x+b) for h,x in zip(hs,a))-loss-baseline
                key=(gain,-loss,-sum(hs))
                if best is None or key>best[0]:
                    best=(key,dict(h=hs,gain=gain,all_bad=baseline+loss,
                                   be_numerator=q*(300+c)+loss,be_denominator=q))
    return dict(**best[1],work=count)
