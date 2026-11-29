"""Conservative within-epoch peak drawdown DP; cents, .01 lots, v=1."""
def optimize(peak, reserve=3328,k=6,b=10,loss=416,cap=150,c=2):
    if any(type(x) is not int for x in (peak,reserve,k,b,loss,cap,c)) or not (peak>=0 and reserve>=0 and k>=1 and 1<=b<300 and 1<=cap<=500 and 0<=c<25 and 300+2*c<=loss<=599+c): raise ValueError("domain")
    if reserve<k*loss: return None
    dp=[None]*301
    dp[b]=(0,())
    for x in range(b,300):
        if dp[x] is None: continue
        p,path=dp[x]
        for y in range(x+2*c+1,301):
            h=min(cap-1,(loss-300-2*c+p)//(b+2*c),(299-c+p)//(b+2*c),
                  (peak-(y-1)-300-2*c)//(b+c),
                  (peak-x-300-2*c-c*(cap-1))//(b+2*c))
            if c: h=min(h,(reserve-k*loss+p)//c)
            if h<0: continue
            v=p+h*(y-x-2*c)
            if dp[y] is None or v>dp[y][0]:
                dp[y]=(v,path+((x,y,h),))
    if dp[300] is None: return None
    p,path=dp[300]
    return 300-2*c+p,path
