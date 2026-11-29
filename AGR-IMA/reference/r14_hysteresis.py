"""Exact integer cents, hundredths lots, unit point value, integer price ticks."""
def hold_band(u,q,x,*,budget):
    if any(type(z) is not int for z in (u,q,x,budget)) or not (q>0 and -300<x<300 and budget>=0):
        raise ValueError("domain")
    # x is signed displacement in current exposure direction from last anchor.
    # budget is maximum additional equity loss from this checkpoint.
    if u>599*q: return None
    adverse=min(300+x,(599*q-u)//q,budget//q)
    return dict(adverse=adverse,favorable=300-x,
                lower=x-adverse,upper=300,
                reaches_adverse_wall=adverse==300+x)

def frontier(u,q,x,credit,budget,*,cap=100,c=2):
    if any(type(z) is not int for z in (u,q,x,credit,budget,cap,c)) or not (0<q<=cap<=500 and -300<x<300 and credit>=0 and budget>=0 and c>=0):
        raise ValueError("domain")
    if u>599*q: return ()
    rows=[]
    for n in range(1,q+1):
        fee=c*(q-n)
        if fee>credit or fee>budget: continue
        z=hold_band(u+fee,n,x,budget=budget-fee)
        if z is not None:
            rows.append(dict(net=n,fee=fee,**z))
    return tuple(rows)

def choose(*args,**kwargs):
    rows=frontier(*args,**kwargs)
    return max(rows,key=lambda z:(z["adverse"],-z["fee"],-z["net"])) if rows else None
