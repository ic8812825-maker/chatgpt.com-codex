"""Exact endpoint reversal frontier: cents, hundredths lots, v=1."""
def frontier(b,s,u,loss,profit,credit,*,cap=100,d=300,c=2):
    if any(type(a) is not int for a in (b,s,u,loss,profit,credit,cap,d,c)) or not (0<s<b and b+s<=cap<=500 and min(loss,profit,credit,c)>=0 and 1<=d<=300):
        raise ValueError("domain")
    if u>599*(b-s): return ()
    rows=[]
    for y in range(s+1):
        for x in range(b+1):
            for h in range(cap-b-s+x+y+1):
                n=s-y+h-b+x
                if n<=0: continue
                receipt=y*(profit-c)
                need=max(0,-receipt,x*(loss+c)+c*h-receipt)
                fee=c*(x+y+h)
                end=u+fee+n*d
                if need>credit or end>599*n: continue
                rows.append(dict(x=x,y=y,h=h,net=n,gross=b+s-x-y+h,fee=fee,need=need,end=end))
    return tuple(rows)

def choose(*args,**kwargs):
    rows=frontier(*args,**kwargs)
    return min(rows,key=lambda a:(a["end"],a["gross"],a["need"])) if rows else None
