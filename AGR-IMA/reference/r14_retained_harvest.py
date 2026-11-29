"""Conditional harvest over retained basket. Cents, hundredths lots, v=1."""
def frontier(u,q,gross,cap,credit,x,a,b,k,j,*,d=300,c=2):
    if any(type(z) is not int for z in (u,q,gross,cap,credit,x,a,b,k,j,d,c)) or not (0<q<=gross<=cap<=500 and 0<a<=x<x+b<d<=300 and min(credit,k,j,c)>=0):
        raise ValueError("domain")
    rows=[]
    for h in range(1,cap-gross+1):
        gain=h*(a-2*c)
        loss=h*(b+2*c)
        if gain<=0: continue
        # Overlay same direction at adverse displacement x; stop at x+b.
        # At most j losses, stop arming after k wins or j losses.
        # Successful paths may approach stop before hitting target.
        worst=u+q*d+j*loss
        active=u+q*x+j*loss+c*h+(q+h)*b
        need=j*loss+c*h
        if worst>599*q or active>599*(q+h) or need>credit: continue
        rows.append(dict(h=h,gain=gain,loss=loss,drift=k*gain-j*loss-q*d,
                         worst=worst,active=active,need=need))
    return tuple(rows)

def choose(*args,**kwargs):
    rows=frontier(*args,**kwargs)
    return max(rows,key=lambda z:(z["drift"],-z["need"])) if rows else None
