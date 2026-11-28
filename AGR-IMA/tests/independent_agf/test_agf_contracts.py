from fractions import Fraction

import pytest

from reference.agf_cost_models import route_cost
from reference.agf_decay_laws import loss_at
from reference.agf_dynamic_exposure import trajectory
from reference.agf_exposure_frontier import candidates
from reference.agf_funding_ledger import deficit_path
from reference.agf_hybrid_optimizer import chart
from reference.agf_independent_reference import cbe
from reference.agf_multistep_recovery import routes
from reference.agf_nonlinear_geometry import zone_integral
from reference.agf_partial_reversal import add_entry, minimal_route
from reference.agf_price_geometry import adverse_anchors, boundaries
from reference.agf_robust_bounds import admissible, bounds
from reference.agf_viability_kernel import greatest


@pytest.mark.parametrize("n", range(20))
def test_cbe_from_independent_geometric_sum(n):
    t = Fraction(1, 2**n)
    u = Fraction("469.2")-2*t
    q,l,c,a,f,be = cbe(u,2*t,"0.5","0.5",500)
    assert q == (Fraction("469.2")-Fraction(3,2)*t)/500
    assert (l,c,f) == (t,t/2,500)
    assert q*a+c == l and q*f-c == u
    assert be == a+f < 600


def test_strict_gate_and_fraction_validation():
    assert tuple(candidates((1,), u=0, loss=1, cost=0, bound=600, max_f=600)) == ()
    opts = tuple(candidates((1,2), u=598, loss=2, cost=1, bound=600, max_f=600))
    assert tuple(row[0] for row in opts) == (2,)
    with pytest.raises(TypeError):
        cbe(.1,2,"0.5","0.5",500)
    with pytest.raises(ValueError, match="zero exposure"):
        cbe(0,2,"0.5",0,500)


@pytest.mark.parametrize("family", ("geometric","telescoping","paired"))
def test_decays_strictly_and_preserve_tail(family):
    observed = [loss_at(2,i,family) for i in range(20)]
    assert all(a>b>0 for a,b in zip(observed,observed[1:]))
    tail = {"geometric":Fraction(1,2**19), "telescoping":Fraction(2,21),
            "paired":Fraction(2,2**10)}[family]
    assert sum(observed)+tail == 2


def test_mirror_anchor_and_alternation():
    assert boundaries(5,1,1,4) == (4,9)
    assert boundaries(-5,-1,1,4) == (-4,-9)
    assert tuple(adverse_anchors(0,1,(1,Fraction(1,2)))) == ((-1,1),(Fraction(-1,2),-1))


def test_minimum_partial_turnover_and_retained_entry():
    route, total = minimal_route("1.44","0.50","0.50","1.44")
    assert total == Fraction("1.88")
    assert route == (("BUY",Fraction("-0.94")),("SELL",Fraction("0.94")))
    assert add_entry(1,100,1,120) == 110
    assert route_cost("3.88",4,0,ticket=1,rate=2)-route_cost(total,2,0,ticket=1,rate=2) == 6


def test_causal_gate_reversal_and_memoryless_primitive():
    policy = lambda prices, old: 2 if prices[-1] >= 1 else 1
    assert tuple(trajectory((0,1,0),1,policy,lambda _: 0)) == ((1,1),(2,-1))
    assert zone_integral(0,2,1,1,2)+zone_integral(2,0,1,1,2) == 0


def test_funding_bounded_net_and_duplicate_rejected():
    event = ("observed",2,0,0)
    assert tuple(deficit_path(5,((1,()),(1,(event,))))) == ((1,0,6),(2,2,5))
    with pytest.raises(ValueError):
        tuple(deficit_path(0,((1,(event,)),(1,(event,)))))


def test_greatest_safety_and_distinct_multistep_goal():
    edges = {"a":("a","r"), "b":("bad",), "r":()}
    acts = lambda s: (0,) if edges[s] else ()
    outcomes = lambda s,a: edges[s]
    viable, terminal, _ = greatest(edges,{"r"},acts,outcomes)
    assert viable == {"a"} and terminal == {"r"}
    assert tuple(routes(5,0,lambda s,u: ((s+1,"F",-3,4),),2)) == ((2,8),)


def test_robust_f_lower_bound_and_hybrid_cost():
    l,g = bounds(1,10,2,1,1,1,1)
    assert (l,g) == (4,7)
    assert admissible(l,g,u=7,risk=4,dd=4,prev_lower=5,net=2)
    assert not admissible(l,g,u=8,risk=4,dd=4,prev_lower=5,net=2)
    candidates_a = ((2,1,1,10,1,1,0,0,1),)
    scores = chart(candidates_a,deficit=5,budget=4,dd_headroom=4,point_value=1,rate=1)
    assert scores and scores[0].score[:2] == (2,2)
