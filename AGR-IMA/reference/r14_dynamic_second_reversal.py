"""Relaxed dynamic second reversal, integer cents and lot units."""
def replay(cost=2, distance=300):
    if type(cost) is not int or not 0<=cost<599 or type(distance) is not int or distance<0:
        raise ValueError("parameters")
    u,r,n=33995,205,-57
    rows=[]
    for t in range(distance+1):
        limit=599 if t<distance else 600
        q=max(1,n,(u-cost*n)//(limit-cost)+1)
        fee=cost*(q-n)
        u+=fee
        r-=fee
        n=q
        rows.append((t,u,r,n,171+n+57))
        if t<distance: u+=n
    return tuple(rows)
