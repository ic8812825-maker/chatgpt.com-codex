"""Independent tiny-grid exhaustion for audit; no optimizer imports."""
from itertools import product


def exhaustive(start, target, *, gross_cap, max_fill, deficit,
               be_cap, unit_value, per_unit, ticket):
    nodes = tuple((b,s) for b,s in product(range(gross_cap+1),repeat=2)
                  if b+s <= gross_cap)
    scores = set()

    def visit(path, cost, turnover, peak):
        b,s = path[-1]
        if deficit+cost >= be_cap*unit_value*abs(b-s):
            return
        if path[-1] == target:
            scores.add((cost,turnover,len(path)-1,peak))
            return
        for n in nodes:
            if n in path:
                continue
            delta = (abs(b-n[0]),abs(s-n[1]))
            if sum(x>0 for x in delta) != 1 or sum(delta)>max_fill:
                continue
            moved = sum(delta)
            visit((*path,n),cost+ticket+per_unit*moved,turnover+moved,max(peak,sum(n)))

    if start in nodes and target in nodes:
        visit((start,),0,0,sum(start))
    return frozenset(a for a in scores if not any(
        a!=b and all(x<=y for x,y in zip(b,a)) for b in scores
    ))
