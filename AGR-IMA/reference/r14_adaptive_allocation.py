"""Exact causal allocation with exogenous success events, integer cents."""
from functools import lru_cache

def solve(required=1,*,credit=601,cap=60,c=2,work=2000000):
    if any(type(x) is not int for x in (required,credit,cap,c,work)) or not (0<=required<=3 and 2<=cap<=100 and 0<=c<40 and credit>=0 and work>0):
        raise ValueError("domain")
    baseline=300+2*c
    floor=max(baseline-credit,300+c-599)
    if floor>0: return None
    policy={}
    count=0
    @lru_cache(None)
    def dp(i,p,k):
        nonlocal count
        if i==3: return p-baseline
        best=None
        for h in range(cap):
            count+=1
            if count>work: raise RuntimeError("INCOMPLETE_RESOURCE_BOUND")
            bad=p-h*(5+2*c)
            good=p+h*((80,160,240)[i]-2*c)
            if bad<floor: continue
            score=dp(i+1,good,max(0,k-1))
            if k<3-i: score=min(score,dp(i+1,bad,k))
            if best is None or score>best[0]: best=(score,h)
        policy[i,p,k]=best[1]
        return best[0]
    value=dp(0,0,required)
    return dict(value=value,first=policy[0,0,required],policy=policy,
                floor=floor,work=count,baseline=baseline)

def action(z,i,p,k):
    # Off-contract histories fall back to HOLD, never assume future success.
    return z["policy"].get((i,p,k),0)
