"""Independent exhaustive simple-path oracle on tiny deterministic grids."""
from fractions import Fraction as F
from itertools import product
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "reference"))
from r9_grid_route import minimum_cost_route

def oracle(start, target, *, gross_cap, max_fill, deficit, be_cap,
           unit_value, per_unit, ticket):
    nodes = [(b,s) for b in range(gross_cap+1)
             for s in range(gross_cap+1-b)]
    def walk(path, cost):
        b,s = path[-1]
        if deficit+cost >= be_cap*unit_value*abs(b-s):
            return None
        if path[-1] == target:
            return cost
        results = []
        for n in nodes:
            if n in path:
                continue
            db,ds = abs(n[0]-b),abs(n[1]-s)
            if (db == 0) == (ds == 0) or db+ds > max_fill:
                continue
            r = walk(path+(n,), cost+ticket+per_unit*(db+ds))
            if r is not None:
                results.append(r)
        return min(results, default=None)
    if start not in nodes or target not in nodes:
        return None
    return walk((start,), F(0))

def test_exhaustive_small_grid():
    nodes = [(b,s) for b in range(4) for s in range(4-b)]
    for start,target,fill,u,rate,fee in product(
            nodes,nodes,(1,2,3),(F(1,2),F(1)),(F(0),F(1,4)),(F(0),F(1,4))):
        kw = dict(gross_cap=3,max_fill=fill,deficit=u,be_cap=2,
                  unit_value=1,per_unit=rate,ticket=fee)
        expected = oracle(start,target,**kw)
        result = minimum_cost_route(start,target,**kw)
        assert (None if result is None else result[0]) == expected
        if result is not None:
            cost,path = result
            assert path[0] == start and path[-1] == target
            total = F(0)
            for i,(b,s) in enumerate(path):
                assert min(b,s)>=0 and b+s<=kw["gross_cap"]
                if i:
                    db,ds=abs(b-path[i-1][0]),abs(s-path[i-1][1])
                    assert (db==0)!=(ds==0) and db+ds<=fill
                    total += fee+rate*(db+ds)
                assert u+total < 2*abs(b-s)
            assert total == cost

def test_sharp_zero_cost_crossing():
    kw=dict(max_fill=2,deficit=F(1,2),be_cap=1,unit_value=1,per_unit=0,ticket=0)
    assert minimum_cost_route((1,0),(0,1),gross_cap=2,**kw) is None
    assert minimum_cost_route((1,0),(0,1),gross_cap=3,**kw)[0] == 0
