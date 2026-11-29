"""Conditional amplitude search and restricted adverse obstruction."""
def replay(a):
    if type(a) is not int or not 1<=a<300: raise ValueError("amplitude")
    u,r,prev=16851,249,0
    rows=[]
    if a<=4: return None
    while u+298>0:
        h=max((j for j in range(max(1,prev),35)
               if u-(a-2)*j<600*(35-j)),default=0)
        if not h: return None
        u-=h*(a-4); r+=h*(a-4); prev=h
        rows.append((h,u,r))
    return tuple(rows)

def optimum():
    return min((len(rows),2*a*len(rows),a,rows)
               for a in range(1,300) if (rows:=replay(a)) is not None)

def adverse_bound(t):
    # Only BUY reductions and SELL additions, no other operations.
    if type(t) is not int or not 0<=t<300: raise ValueError("distance")
    x=249//(302-t)
    h=1+x
    q=35+x+h
    u=16851+35*t
    return u,q,u>=600*q

def continuation(u,h,a):
    return u-35*a+2*h-(35-h)*(300-a)
