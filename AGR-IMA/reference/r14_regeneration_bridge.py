"""U12M endpoint reversal family, integer cents and .01 lots."""
def frontier():
    rows=[]
    for x in range(76):
        for y in range(23):
            for z in range(26):
                f=2*(x+y+z)
                r=1463-300*x+200*y-f
                p=x-y-z-28
                g=122-x-y-z
                for h in range(151-g):
                    n=p+h
                    u=16637+f+2*h
                    if n<=0 or r<2*h or u>=600*n: continue
                    rows.append((u+300*n,g+h,u,x,y,z,h,n,r-2*h))
    return tuple(sorted(rows))

def safe_distance(row):
    _,_,u,_,_,_,_,n,_=row
    return (600*n-1-u)//n
