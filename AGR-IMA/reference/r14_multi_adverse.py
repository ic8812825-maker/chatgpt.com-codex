"""Restricted first adverse segment and optimistic same-epoch lower bound.
Integer cents and hundredths of lots, point value 1, whole-point BE <=599.
"""
def first(u,reserve,*,c=2):
    if any(type(x) is not int or x<0 for x in (u,reserve,c)): raise ValueError("domain")
    rows=[]
    for x in range(37):
        for y in range(16):
            for z in range(49):
                q=27+x-y-z
                if q<=0: continue
                fee=c*(x+y+z)
                receipt=(200-c)*y
                need=max(0,-receipt,(300+c)*x+c*z-receipt)
                w=u+fee
                if need<=reserve and w+300*q<=599*q:
                    rows.append((w+300*q,need,99-x-y-z,x,y,z,q,w))
    return min(rows) if rows else None

def optimistic(u,cap,horizon):
    if any(type(x) is not int for x in (u,cap,horizon)) or u<=0 or cap<=0 or not 0<=horizon<=10000: raise ValueError("domain")
    rows=[]
    for _ in range(horizon):
        q=(u+298)//299
        if q>cap: break
        u+=300*q
        rows.append((q,u))
    return tuple(rows)
