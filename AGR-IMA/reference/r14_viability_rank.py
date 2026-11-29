"""Exact relaxed flat-to-flat viability benchmark, integer cents/lots."""
def kernel(budget,cap,*,d=300,c=2,t=0,geometry="relative",work=1000000):
    if any(type(x) is not int for x in (budget,cap,d,c,t,work)) or not (0<=budget<=60000 and 1<=cap<=500 and 1<=d<=300 and c>=0 and t>=0 and work>0 and geometry in ("relative","wall")):
        raise ValueError("domain")
    # Entry and exit fees each c*q+t; active OWN basis resets only at flat.
    rows=[]
    for q in range(1,cap+1):
        fee=c*q+t
        adverse=d if geometry=="relative" else 0
        if fee+q*adverse>599*q: continue
        loss=q*d+2*fee
        gain=q*d-2*fee
        rows.append((q,fee,loss,gain))
    if not rows: return dict(kernel=False,rank=0,action=None)
    if geometry=="relative":
        q,fee,loss,gain=min(rows,key=lambda z:(z[2],z[0]))
        return dict(kernel=False,rank=budget//loss,action=q,loss=loss)
    # At a wall only inward direction is allowed; backtracking stays inside.
    # Require nonnegative checkpoint drift and enough cash for initial fee.
    feasible=[z for z in rows if z[3]>=0 and z[1]<=budget]
    if not feasible: return dict(kernel=False,rank=0,action=None)
    q,fee,loss,gain=max(feasible,key=lambda z:(z[3],-z[0]))
    return dict(kernel=True,rank=None,action=q,gain=gain,bootstrap=fee,
                recovery=gain>0,peak_drawdown_bound=q*d+fee)
