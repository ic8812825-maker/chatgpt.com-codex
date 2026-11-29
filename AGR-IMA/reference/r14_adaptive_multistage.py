"""Bounded causal minimax; conditional payoff, unconditional prefix safety."""
from fractions import Fraction as F
from functools import lru_cache
from .r9_ledger import exact

def solve(q,cap,stages,credit,required=0,*,D=300,v=1,c=2,tick=1,work=200000):
    exact(q,cap,credit,D,v,c,tick)
    q,cap,credit,D,v,c,tick=map(F,(q,cap,credit,D,v,c,tick))
    if not 0<q<=cap<=5 or min(D,v,tick)<=0 or min(c,credit)<0 or D%tick or any((z*100).denominator!=1 for z in (q,cap)) or type(stages) is not tuple or not 1<=len(stages)<=8 or type(required) is not int or not 0<=required<=len(stages) or type(work) is not int or work<1:
        raise ValueError("domain")
    ss=[]
    prev=0
    for x,a,b in stages:
        exact(x,a,b)
        x,a,b=map(F,(x,a,b))
        if not prev<x or not 0<a<=x or not 0<b or x+b>=D or any(z%tick for z in (x,a,b)) or v*a<=2*c:
            raise ValueError("stage")
        ss.append((x,a,b))
        prev=x+b
    B=(-(-F(600)//tick)-1)*tick
    baseline=q*(v*D+2*c)
    floor=max(c*q+v*q*D-v*q*B,baseline-credit)
    if floor>0: return None
    count=0
    policy={}
    @lru_cache(None)
    def dp(i,p,k):
        nonlocal count
        if i==len(ss): return p-baseline
        x,a,b=ss[i]
        best=None
        for j in range(int((cap-q)*100)+1):
            count+=1
            if count>work: raise RuntimeError("INCOMPLETE_RESOURCE_BOUND")
            h=F(j,100)
            bad=p-h*(v*b+2*c)
            good=p+h*(v*a-2*c)
            if bad<floor or credit-c*q+p<c*h: continue
            # Full adverse endpoint bound also covers overlay and post-close prefixes.
            vals=[]
            if k<=len(ss)-i-1:
                vals.append(dp(i+1,bad,k))
            vals.append(dp(i+1,good,max(0,k-1)))
            score=min(vals)
            if best is None or score>best[0]:
                best=(score,h)
        if best is None: raise AssertionError("HOLD must remain feasible")
        policy[i,p,k]=best[1]
        return best[0]
    value=dp(0,F(0),required)
    return dict(value=value,first=policy[0,F(0),required],policy=policy,
                work=count,off_contract_action=F(0),baseline=baseline)
