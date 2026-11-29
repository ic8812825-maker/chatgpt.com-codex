"""Matched historical reduction and protected overlay frontier, cents/lots."""
def frontier(u,q,gross,cap,reserve,matched,buy_loss,sell_profit,*,d=100,c=2,k=2):
    if any(type(x) is not int for x in (u,q,gross,cap,reserve,matched,buy_loss,sell_profit,d,c,k)) or not (0<q<=gross<=cap<=500 and 0<=matched<=(gross-q)//2 and min(reserve,buy_loss,sell_profit,c)>=0 and 0<d<=150 and k>=1):
        raise ValueError("domain")
    rows=[]
    for z in range(matched+1):
        # Close profitable SELL first, then matched BUY.
        receipt=z*(sell_profit-c)
        debit=z*(buy_loss+c)
        if reserve<max(0,-receipt,debit-receipt): continue
        r=reserve+receipt-debit
        w=u+2*c*z
        g=gross-2*z
        for h in range(1,min(q-1,cap-g)+1):
            loss=h*(d+2*c)
            if d<=2*c or r<k*loss or w+q*d>599*q: continue
            if w+2*q*d+loss>599*q: continue
            if w+q*d+c*h+(q+h)*d>599*(q+h): continue
            if w-q*d+c*h+(q-h)*d>599*(q-h): continue
            rows.append((z,h,w,r,g,r-k*loss))
    return tuple(rows)

def choose(*args,**kwargs):
    rows=frontier(*args,**kwargs)
    return min(rows,key=lambda x:(-x[1],-x[0],-x[5])) if rows else None
