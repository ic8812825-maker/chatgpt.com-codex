"""Exact one-action structural frontier, two-sided first-hit envelope."""
from fractions import Fraction as F
from .r9_ledger import exact

def frontier(q,u,loss,credit,cap,up,down,*,v=1,c=2,tick=1):
    exact(q,u,loss,credit,cap,up,down,v,c,tick)
    q,u,loss,credit,cap,up,down,v,c,tick=map(F,(q,u,loss,credit,cap,up,down,v,c,tick))
    if not 0<q<=cap<=5 or min(up,down,v,tick)<=0 or min(loss,credit,c)<0 or any((z*100).denominator!=1 for z in (q,cap)) or any(z%tick for z in (up,down)):
        raise ValueError("domain")
    B=(-(-F(600)//tick)-1)*tick
    if u>v*q*B: return ()
    rows=[]
    # Reduction retains original entry; hedge retains entire original MAIN.
    for kind,maximum in (("REDUCE",q),("HEDGE",cap-q)):
        for j in range(int(maximum*100)+1):
            if kind=="HEDGE" and j==0: continue
            z=F(j,100)
            net=q-z
            gross=net if kind=="REDUCE" else q+z
            fee=c*z
            need=fee+(loss*z if kind=="REDUCE" else 0)
            if net==0 or need>credit: continue
            U=u+fee
            end_up=U-v*net*up
            end_down=U+v*net*down
            be=max(F(0),U,end_up,end_down)/(v*abs(net))
            if be>B: continue
            rows.append(dict(kind=kind,volume=z,net=net,gross=gross,fee=fee,
                credit=need,be=be,worst=max(end_up,end_down),
                up=end_up,down=end_down))
    return tuple(rows)

def choose(*args,**kw):
    rows=frontier(*args,**kw)
    return min(rows,key=lambda z:(z["worst"],z["gross"],z["credit"])) if rows else None
