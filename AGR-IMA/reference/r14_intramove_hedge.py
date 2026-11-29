"""One-shot hedge within original walls; exact cents and .01 lots, v=1."""
def evaluate(q,h,a,b,*,c=2):
    if any(type(x) is not int for x in (q,h,a,b,c)) or not (1<=q<=500 and 1<=h<=500 and h!=q and 1<=b<=a<300 and 0<=c<150):
        raise ValueError("domain")
    n=q-h
    u=q*(a+c)+c*h
    hedge_worst=u+max(n*(300-a),-n*b)
    stop_worst=q*(300+c)+h*(b+2*c)
    safe=(300+c<=599 and hedge_worst<=599*abs(n) and stop_worst<=599*q)
    direct=q*(300-2*c)
    target=-q*(300+2*c)+h*(300-a-2*c)
    stopped_up=direct-h*(b+2*c)
    stopped_down=-q*(300+2*c)-h*(b+2*c)
    # Conservative earmark covers both opening fees and all realized losses.
    credit=q*(300+2*c)+h*(b+2*c)
    return dict(safe=safe,net=n,gross=q+h,hedge_worst=hedge_worst,
                stop_worst=stop_worst,direct=direct,target=target,
                stopped_up=stopped_up,stopped_down=stopped_down,credit=credit)

def frontier(q,a,b,reserve,*,cap=150,c=2):
    if any(type(x) is not int for x in (q,a,b,reserve,cap,c)) or not (0<=reserve and 1<=q<=cap<=500 and 1<=b<=a<300 and 0<=c<150):
        raise ValueError("domain")
    rows=[]
    for h in range(1,cap-q+1):
        if h==q: continue
        p=evaluate(q,h,a,b,c=c)
        if p["safe"] and p["credit"]<=reserve: rows.append((h,p))
    return tuple(rows)
