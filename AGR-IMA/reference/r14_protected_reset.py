"""Conditional protected reset, cents and hundredths lots, v=1."""
def frontier(k,cap=150,c=2):
    if any(type(x) is not int for x in (k,cap,c)) or not (k>=0 and 112<=cap<=500 and 0<=c<150): raise ValueError("domain")
    rows=[]
    for h in range(cap-112+1):
        if c*h>5298: continue
        q=20+h
        reserve=5298-c*h+300*q-11000-c*(113+h)
        adverse=5848+c*h+300*q
        if adverse>599*q or reserve<k*(300+2*c): continue
        aggregate=5848+c*h-300*q+c*(113+h)
        rows.append((h,reserve,adverse,aggregate,q))
    return tuple(rows)

def choose(k,cap=150,c=2):
    rows=frontier(k,cap,c)
    return rows[0] if rows else None

def group(reserve,failures,successes,c=2):
    """Worst ordering: all adverse first; one-lot-grid post-open checkpoints."""
    if any(type(x) is not int for x in (reserve,failures,successes,c)) or min(reserve,failures,successes,c)<0 or c>=150: raise ValueError("domain")
    loss=300+2*c
    gain=300-2*c
    drift=successes*gain-failures*loss
    return reserve>=failures*loss,drift,reserve+drift
