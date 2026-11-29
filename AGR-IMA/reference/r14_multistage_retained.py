"""Greedy latest-safe tick close policy on a monotone adverse path."""
def replay(x):
    if type(x) is not int or not 0<=x<34: raise ValueError("x")
    n=34-x; u=9920+2*x; r=80-2*x; t=0
    legs=[4,29,25]; steps=[]
    if u>=600*n: return None
    while t<300:
        d=min(300-t,(600*n-1-u)//n)
        u+=d*n; t+=d
        if t==300: break
        i=next((i for i,e in enumerate((100,-100,-300)) if legs[i] and r+t+e-2>=0),None)
        if i is None: return None
        legs[i]-=1; r+=t+(100,-100,-300)[i]-2
        u+=2; n+=1
        steps.append((t,i,u,r,n))
    return u,r,n,150-x-len(steps),tuple(steps)

def frontier():
    return min((row[0],x,row) for x in range(34) if (row:=replay(x)) is not None)
