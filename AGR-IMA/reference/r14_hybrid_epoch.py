"""Endpoint reversal versus true flat reset at U11H checkpoint.
Units cents and hundredths lots, v=1, linear fee c=2.
"""
def compare(u=5788,reserve=5358,cap=150,c=2):
    if any(type(x) is not int for x in (u,reserve,cap,c)) or not (u>=0 and reserve>=0 and 82<=cap<=500 and c>=0): raise ValueError("domain")
    best=None
    count=0
    for y in range(15):
        for z in range(33):
            for h in range(cap-82+y+z+1):
                q=y+z+h-10
                fee=c*(y+z+h)
                need=(100+c)*y+(300+c)*z+c*h
                if q<=0 or need>reserve or u+fee+300*q>599*q: continue
                row=(u+fee+300*q,need,82-y-z+h,y,z,h)
                count+=1
                if best is None or row<best: best=row
    flat_need=11000+82*c
    # Flat closure realizes historical losses, but changes wealth only by fees.
    reset=None
    if reserve>=flat_need+c and c+300<=599:
        reset=(u+82*c+c+300,flat_need+c,1,c+300)
    return best,count,flat_need,reset
