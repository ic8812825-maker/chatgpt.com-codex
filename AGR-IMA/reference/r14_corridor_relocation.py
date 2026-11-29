"""Flat-to-flat moving corridor benchmark; cents and hundredths lots, v=1."""
def frontier(b,failures,budget,cap,*,d=300,c=2,t=0):
    if any(type(x) is not int for x in (b,failures,budget,cap,d,c,t)) or not (1<=b<=300 and 1<=d<=300 and failures>=0 and budget>=0 and 1<=cap<=500 and c>=0 and t>=0):
        raise ValueError("domain")
    rows=[]
    for q in range(1,cap+1):
        fee=c*q+t
        loss=q*b+2*fee
        gain=q*d-2*fee
        drift=gain-failures*loss
        # At most failures consecutive failures before a success.
        # A successful path may visit one tick before the adverse wall.
        bootstrap=max(failures*loss+fee+q*(b-1), (failures-1)*loss+loss if failures else 0)
        # Conservative peak drawdown including backtracking from favorable wall minus one tick.
        drawdown=q*(d-1)+bootstrap
        if fee+q*b>599*q or bootstrap>budget or drift<=0: continue
        rows.append(dict(q=q,fee=fee,loss=loss,gain=gain,drift=drift,
                         bootstrap=bootstrap,drawdown_bound=drawdown,
                         be_numerator=fee+q*b,be_denominator=q))
    return tuple(rows)

def choose(*args,**kwargs):
    rows=frontier(*args,**kwargs)
    return max(rows,key=lambda z:(z["drift"],-z["bootstrap"],-z["q"])) if rows else None
