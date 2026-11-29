"""Exact relaxed optimum on a monotone adverse grid, unchanged OWN epoch."""
from fractions import Fraction as F
from .r9_ledger import exact

def relaxed(deficit,steps,*,tick=1,v=1,lot_step=F(1,100),net_cap=None):
    """Zero costs, arbitrary instantaneous net adjustment, fixed sign.
    BE rounded up to tick strictly below 600 at every active endpoint.
    Returns minimum deficit and exposure path, or raises if cap fails.
    Not an executable funding or position route.
    """
    exact(deficit,steps,tick,v,lot_step)
    if type(steps) is not int or not 0<=steps<=10000 or deficit<0 or min(tick,v,lot_step)<=0:
        raise ValueError("domain")
    if net_cap is not None:
        exact(net_cap)
        if net_cap<=0: raise ValueError("cap")
    B=(-(-F(600)//tick)-1)*tick
    if B<=tick: raise ValueError("grid")
    u=F(deficit)
    path=[]
    for _ in range(steps):
        q=lot_step*max(1,-(-u//(v*lot_step*(B-tick))))
        if net_cap is not None and q>net_cap: raise ValueError("cap")
        u+=v*q*tick
        path.append(q)
    return u,tuple(path)

def eventwise_loss(nets,moves,*,v=1,c=0):
    """Every move adverse or neutral; nets includes final checkpoint."""
    if type(nets) is not tuple or type(moves) is not tuple or len(nets)!=len(moves)+1 or len(moves)>100000:
        raise ValueError("domain")
    exact(v,c,*nets,*moves)
    if v<=0 or c<0 or any(q*d>0 for q,d in zip(nets,moves)):
        raise ValueError("not adverse")
    return sum(-v*q*d+c*abs(b-q) for q,b,d in zip(nets,nets[1:],moves))
