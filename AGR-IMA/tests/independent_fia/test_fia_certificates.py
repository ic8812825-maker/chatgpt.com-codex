"""Audit characterization and independent small-graph regressions."""
from dataclasses import replace
from fractions import Fraction as F
from itertools import product
from pathlib import Path
import sys

import pytest

sys.path.insert(0,str(Path(__file__).resolve().parents[2]/"reference"))
from fia_route_oracle import exhaustive
from reference.r7_outcome_kernel import audit_levels
from reference.r7_graph_optimizer import Edge, policy_frontier
from reference.r7_robust_threshold import minimum_exposure
from r9_grid_route import minimum_cost_route
from r9_ledger import Ledger, Leg, close, open_leg, remark
from r9_pareto_route import pareto_routes
from r9_phase_certificate import Limits, certify
from agr_ima_math.be_model import solve


@pytest.mark.parametrize("fee,rate", ((0,0),(F(1,4),0),(0,F(1,4)),(F(1,4),F(1,4))))
def test_independent_cost_and_pareto_grid(fee,rate):
    nodes = tuple((b,s) for b,s in product(range(4),repeat=2) if b+s<=3)
    for start,target,fill in product(nodes,nodes,(1,2,3)):
        kw = dict(gross_cap=3,max_fill=fill,deficit=F(1,2),
                  be_cap=1,unit_value=1,ticket=fee,per_unit=rate)
        expected = exhaustive(start,target,**kw)
        route = minimum_cost_route(start,target,**kw)
        assert (None if route is None else route[0]) == min(
            (score[0] for score in expected),default=None,
        )
        actual = dict(pareto_routes(start,target,**kw))
        assert set(actual) == expected
        for metrics,path in actual.items():
            moves = [sum(abs(a-b) for a,b in zip(left,right)) for left,right in zip(path,path[1:])]
            assert metrics == (fee*len(moves)+rate*sum(moves),sum(moves),len(moves),max(map(sum,path)))


def test_sharp_crossing_and_two_side_counterexample():
    kw = dict(max_fill=2,deficit=F(1,2),be_cap=1,unit_value=1,ticket=0,per_unit=0)
    assert minimum_cost_route((1,0),(0,1),gross_cap=2,**kw) is None
    assert minimum_cost_route((1,0),(0,1),gross_cap=3,**kw)[0] == 0
    # An atomic simultaneous edge is safe at endpoints but absent from the R9 graph.
    assert all(sum(n)==abs(n[0]-n[1])==1 for n in ((1,0),(0,1)))


def test_cash_equation_retained_entry_and_last_close():
    start = Ledger(100,1000,2,1015,1,(Leg("B",1,90),))
    after = close(start,"B",F(1,2),99,1,1)
    assert after.equity-start.equity == -F(3,2)
    assert after.deficit-start.deficit == F(1,2)
    assert after.legs == (Leg("B",F(1,2),90),)
    moved = remark(after,98,1)
    assert moved.wealth == after.wealth-1
    flat = close(moved,"B",F(1,2),98,1,0)
    assert flat.wealth == moved.wealth and not flat.legs
    with pytest.raises(ValueError):
        close(moved,"B",F(1,2),98,1,1)
    with pytest.raises(ValueError):
        close(start,"B",F(1,2),99,-1,1)


def test_characterize_id_reuse_and_duplicate_partial():
    s = Ledger(100,100,0,101,1,(Leg("B",1,100),))
    once = close(s,"B",F(1,4),100,0,0)
    twice = close(once,"B",F(1,4),100,0,0)
    assert twice.net == F(1,2) and twice.turnover == F(1,2)
    flat = close(s,"B",1,100,0,0)
    reopened = open_leg(flat,"B",1,100,0,0)
    assert reopened.legs == s.legs


def test_forged_phase_snapshots_and_unknown_margin():
    s = Ledger(100,100,0,101,1,(Leg("B",1,100),))
    forged = replace(s,cash=1000)
    limits = Limits(2,2,600,2,2,2)
    def result(routes,complete,margin=lambda _: True):
        return certify(s,routes,limits,complete=complete,margin=margin,peak=100)
    assert result(((forged,),),True) == "SAFE_DECLARED_SNAPSHOTS"
    assert result(((forged,),),False) == "UNKNOWN"
    assert result(((forged,),),True,lambda _:None) == "UNKNOWN"
    assert result(((remark(s,97,0),s),),True) == "UNSAFE"
    assert result(((s,),),True) == "SAFE_DECLARED_SNAPSHOTS"


def test_characterize_generator_false_pass_and_exhaustion():
    labels = audit_levels(("s",),(),{"s":{"a":iter(())}},1)
    assert labels["SAFE_FOR_N"] == {"s"}
    assert labels["FOR_ALL_OUTCOMES"] == {"s"}
    assert labels["EXISTS_RECOVERY_PATH"] == set()
    edge = Edge("s",0,0,0,0)
    stable = {"s":{"a":(edge,)}}
    transient = {"s":{"a":iter((edge,))}}
    assert policy_frontier(("s",),(),stable,"s",2)[0] == "EXACT_FINITE_GRID"
    assert policy_frontier(("s",),(),transient,"s",2)[0] == "NO_VALID_ACTION"


@pytest.mark.parametrize("bad", (True,0.1,float("nan")))
def test_arithmetic_types_fail_closed(bad):
    with pytest.raises(TypeError):
        Leg("B",bad,100)
    with pytest.raises(TypeError):
        solve(bad,1)
    with pytest.raises(TypeError):
        pareto_routes((1,0),(0,1),gross_cap=3,max_fill=2,
                      deficit=bad,be_cap=1,unit_value=1,per_unit=0,ticket=0)


def test_be_and_gap_boundary_r7():
    assert solve(F(59999,100),1).below()
    assert not solve(F(59999,100),1,1).below()
    assert not solve(600,1).below()
    assert solve(0,0).distance == 0
    assert solve(1,0).distance is None
    assert minimum_exposure(F("467.20"),F(".01"),F("2.1"),498,F(".05"),600,2,1) is None
    assert minimum_exposure(F("467.20"),F(".01"),F("2.1"),498,F(".05"),600,F("2.05"),1)[1] == F("2.024")
