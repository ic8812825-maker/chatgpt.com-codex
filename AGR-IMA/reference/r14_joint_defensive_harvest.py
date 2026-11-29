"""U12R fixed fifth-ticket family; cents and hundredths of lots."""
def frontier(cap):
    rows=[]
    for h in range(1,min(124,cap-149)+1):
        q=35+h
        u=16851+2*h
        if u+300*q>=600*q: continue
        for a in range(5,300):
            if u-h*(a-2)>=600*35: continue
            gain=h*(a-4)
            target=u+2*(149+h)
            k=(target+gain-1)//gain
            rows.append((k,2*a*k,u+300*q,h,a,149+h,k*gain-target))
    return tuple(sorted(rows))

def minimum_risk(cap):
    return min(frontier(cap),key=lambda x:(x[2],x[0],x[1]),default=None)
