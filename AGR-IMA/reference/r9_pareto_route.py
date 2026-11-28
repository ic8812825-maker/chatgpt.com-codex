"""Exact Pareto search for the restricted R9 fixed-mark full-fill graph."""
from fractions import Fraction as F
from collections import deque

def pareto_routes(start, target, *, gross_cap, max_fill, deficit,
                  be_cap, unit_value, per_unit, ticket):
    start,target=tuple(start),tuple(target)
    if len(start)!=2 or len(target)!=2:
        raise ValueError("two side volumes required")
    if any(type(x) is not int or x<0 for x in (*start,*target,gross_cap,max_fill)) or max_fill==0:
        raise ValueError("invalid integer grid")
    if any(type(x) not in (int,F) for x in (deficit,be_cap,unit_value,per_unit,ticket)):
        raise TypeError("exact rational parameters required")
    if min(deficit,be_cap,unit_value)<=0 or min(per_unit,ticket)<0:
        raise ValueError("invalid monetary parameters")
    def safe(n,c):
        return min(n)>=0 and sum(n)<=gross_cap and deficit+c<be_cap*unit_value*abs(n[0]-n[1])
    if not safe(start,0) or not safe(target,0):
        return ()
    def dominates(a,b):
        return all(x<=y for x,y in zip(a,b))
    # Metrics: cost, turnover in grid units, operation count, peak gross.
    initial=(F(0),0,0,sum(start))
    labels={start:{initial:(start,)}}
    queue=deque([(start,initial)])
    while queue:
        node,m=queue.popleft()
        if m not in labels[node]:
            continue
        path=labels[node][m]
        if node==target:
            continue
        for side in (0,1):
            for d in range(-min(max_fill,node[side]),min(max_fill,gross_cap-sum(node))+1):
                if not d:
                    continue
                nxt=list(node)
                nxt[side]+=d
                nxt=tuple(nxt)
                c=m[0]+ticket+per_unit*abs(d)
                if not safe(nxt,c):
                    continue
                nm=(c,m[1]+abs(d),m[2]+1,max(m[3],sum(nxt)))
                bucket=labels.setdefault(nxt,{})
                if any(dominates(old,nm) for old in bucket):
                    continue
                for old in tuple(bucket):
                    if dominates(nm,old):
                        del bucket[old]
                bucket[nm]=path+(nxt,)
                queue.append((nxt,nm))
    return tuple(sorted(labels.get(target,{}).items()))
