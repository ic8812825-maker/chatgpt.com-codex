"""Two-leg neutral checkpoint, exact cents and hundredths lots."""
from .r14_neutral_reinvest import choose

def frontier(q,buy_entry,sell_entry,u,reserve,dd,cap,limit,*,a=100,b=10,c=2,k=6):
    if any(type(x) is not int for x in (q,buy_entry,sell_entry,u,reserve,dd,cap,limit,a,b,c,k)) or not (1<=q<=250 and 2*q<=cap<=500 and min(reserve,dd,limit,c,k)>=0): raise ValueError("domain")
    rows=[]
    for z in range(q):
        fee=2*c*z
        debit=z*(buy_entry-sell_entry)+fee
        # Profit-first matched closes at same mark; positive receipts credited once.
        R=reserve-debit
        if R<0 or dd+fee>limit: continue
        U=u+fee
        gross=2*(q-z)
        nxt=choose(U,R,dd+fee,gross,cap,limit,a=a,b=b,c=c,k=k)
        if nxt is None: continue
        drift,h,L,G,bound,next_dd=nxt
        rows.append((drift-fee,-z,h,U,R,gross,bound,next_dd))
    return tuple(sorted(rows,reverse=True))

def select(*args,**kwargs):
    return next(iter(frontier(*args,**kwargs)),None)
