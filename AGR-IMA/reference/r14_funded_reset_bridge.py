"""Neutral-to-flat bridge; integer cents, .01 lots, v=1, same-mark fills."""
def bridge(q,buy,sell,mark,u,reserve,dd,limit,*,c=2,cap=150):
    if any(type(x) is not int for x in (q,buy,sell,mark,u,reserve,dd,limit,c,cap)) or not (1<=q<=250 and 1<=cap<=500 and min(reserve,dd,limit,c)>=0):
        raise ValueError("domain")
    receipts=sorted((q*(mark-buy-c),q*(sell-mark-c)),reverse=True)
    debit=-sum(receipts)
    need=max(0,-receipts[0],debit)
    fee=2*c*q
    R=reserve-debit
    D=dd+fee
    U=u+fee
    if need>reserve or D>limit:
        return {"status":"BLOCKED_FLAT","need":need,"fee":fee}
    rows=[]
    for h in range(1,cap+1):
        loss=h*(300+2*c)
        if 300+c>599 or (599+2*c)*h>limit: continue
        n=max(0,min(R,limit-D)//loss)
        if n: rows.append((n,h,loss))
    return {"status":"FLAT_FUNDED","need":need,"fee":fee,"u":U,"reserve":R,"dd":D,
            "actions":tuple(rows),"best":min(rows,key=lambda x:(-x[0],x[1]),default=None)}

def harvest_needed(q,buy,sell,u,reserve,dd,limit,n,*,c=2):
    """Minimum checkpoint gain for n .01-lot blocks; gain reduces DD to zero.
    Assumes gain is realized and earmarkable, not a guaranteed market outcome.
    """
    if any(type(x) is not int for x in (q,buy,sell,u,reserve,dd,limit,n,c)) or not (1<=q<=250 and min(reserve,dd,limit,c,n)>=0): raise ValueError("domain")
    fee=2*c*q; debit=q*(buy-sell)+fee; loss=n*(300+2*c)
    if 300+c>599 or (n and 599+2*c>limit) or fee+loss>limit: return None
    return max(0,debit+loss-reserve,dd+fee+loss-limit)
