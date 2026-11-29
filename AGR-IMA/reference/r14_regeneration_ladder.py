"""Conditional regeneration with actual flat epochs, integer cents and .01 lots."""
def ladder(k,*,c=2,cap=150,epsilon=1):
    if any(type(x) is not int for x in (k,c,cap,epsilon)) or not (0<=k<=100 and 0<=c<150 and 1<=cap<=500 and epsilon>=1): raise ValueError("domain")
    G=300-2*c; L=300+2*c
    s=0; rows=[]
    for i in range(k+1):
        h=max(1,(s+epsilon+G-1)//G)
        if h>cap: return None
        rows.append((h,s,G*h-s))
        s+=L*h
    # Every trial can move to -299 before a favorable exit.
    # Final trial is guaranteed favorable only by the conditional contract.
    credit=max([s0+L*h for h,s0,_ in rows[:-1]]+[rows[-1][1]+c*rows[-1][0]])
    excursion=max(s0+(300+2*c)*h for h,s0,_ in rows)
    peak_above=max(300*h for h,_,_ in rows)
    return {"rows":tuple(rows),"credit":credit,"excursion":excursion,
            "group_peak_bound":excursion+peak_above,"gain":min(g for _,_,g in rows)}

def admissible(k,reserve,dd,limit,*,c=2,cap=150,epsilon=1):
    if any(type(x) is not int for x in (reserve,dd,limit)) or min(reserve,dd,limit)<0: raise ValueError("domain")
    p=ladder(k,c=c,cap=cap,epsilon=epsilon)
    return p is not None and reserve>=p["credit"] and max(dd+p["excursion"],p["group_peak_bound"])<=limit

def max_failures(reserve,dd,limit,*,c=2,cap=150,epsilon=1):
    return max((k for k in range(101) if admissible(k,reserve,dd,limit,c=c,cap=cap,epsilon=epsilon)),default=-1)
