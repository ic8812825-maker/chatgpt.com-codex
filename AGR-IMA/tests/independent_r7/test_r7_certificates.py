from fractions import Fraction as F
from itertools import product

import pytest

from reference.r6_irb_discrete import State, solver
from reference.r7_graph_optimizer import Edge, policy_frontier
from reference.r7_outcome_kernel import Reset, audit_levels, reset_transition
from reference.r7_robust_threshold import minimum_exposure
from reference.r7_token_bounds import strict_horizon


def exhaustive(u, budget, prior, depth, full):
    """Independent small integer oracle by expanding finite contingent histories."""
    if u <= 0 or depth == 0:
        return True
    for q, a, f in product((1,2),(1,2),(2,3)):
        loss = q*a+q
        gain = q*f-q
        if u+loss >= 6*q or loss > budget or (prior is not None and prior <= loss):
            continue
        if full and gain < u:
            continue
        left = exhaustive(u+loss,budget-loss,loss,depth-1,full)
        right = exhaustive(u-gain,budget,prior,depth-1,full)
        if left and right:
            return True
    return False


@pytest.mark.parametrize("full", (False, True))
def test_r6_safety_against_small_exhaustive_oracle(full):
    viable, _ = solver((1,2),(1,2),(2,3),1,6,full_only=full)
    for u,b,prior,n in product(range(-1,5),range(5),(None,2,4),range(4)):
        assert viable(State(u,b,prior),n) is exhaustive(u,b,prior,n,full)


def test_reset_guards_and_overshoot():
    for args in ((Reset(1,3),1,1,3,-2,600),
                 (Reset(598,3),1,1,3,1,600),
                 (Reset(1,3,2),1,1,3,1,600)):
        with pytest.raises(ValueError):
            reset_transition(*args)
    result = dict(reset_transition(Reset(1,2),1,1,3,0,600))
    assert result["F"].u == -2 and result["F"].budget == 2
    assert result["A"].u == 2 and result["A"].budget == 1
    with pytest.raises(TypeError):
        Reset(.5,1)


def test_separate_terminal_and_empty_outcomes():
    graph = {"root": {"attempt": ("root","finish")}, "stuck":{"bad":()}}
    statuses = audit_levels(graph.keys()|{"finish"},{"finish"},graph,3)
    assert statuses["SAFE_FOR_N"] == {"root","finish"}
    assert statuses["EXISTS_RECOVERY_PATH"] == {"root","finish"}
    assert statuses["FOR_ALL_OUTCOMES"] == {"finish"}
    assert statuses["NO_VALID_ACTION"] == {"stuck"}
    assert audit_levels(("stuck",),(),{},0)["RECOVERED"] == set()


def test_strict_token_infimum_and_boundary_price():
    u = F("467.20")
    threshold = 2*u/498
    assert strict_horizon(u,2,1,500,600,1,2) == threshold
    assert strict_horizon(u,threshold,1,500,600,1,2) is None
    assert strict_horizon(u,2,1,500,600,1,3) is None
    assert strict_horizon(499,2,1,500,600,1,1) == 1
    assert strict_horizon(499,3,1,500,600,1,2) is None
    assert strict_horizon(1,2,1,1,600,1,1) is None


def test_exact_robust_tick_under_two_budgets():
    u,step = F("467.20"),F(".01")
    assert minimum_exposure(u,step,2,499,0,600,2,1) == (
        F(".94"),F("1.88"),F("469.06"),
    )
    args = (u,step,F("2.1"),498,F(".05"),600)
    assert minimum_exposure(*args,2,1) is None
    assert minimum_exposure(*args,F("2.05"),1) == (F(".94"),F("2.024"),F("468.07"))


def test_pareto_frontier_safety_and_resource_bound():
    g = {"root": {"a":(Edge("finish",2,2,1,3),Edge("finish",1,1,2,1)),
                  "b":(Edge("finish",1,3,1,3),)},
         "finish": {}}
    status, rows = policy_frontier(g,{"finish"},g,"root",1,finish=True)
    assert status == "EXACT_FINITE_GRID"
    assert set(rows) == {(2,2,2,2,3),(1,1,3,1,3)}
    assert policy_frontier(g,{"finish"},g,"root",1,finish=True,limit=1)[0] == "BLOCKED_RESOURCE"


def test_pareto_independent_full_two_level_policy_tree():
    g = {"root":{"a":(Edge("left",1,1,1,4),Edge("right",2,1,0,2))},
         "left":{"x":(Edge("finish",1,1,1,1),),"y":(Edge("finish",0,3,2,3),)},
         "right":{"x":(Edge("finish",0,0,0,0),),"y":(Edge("finish",1,1,0,2),)},
         "finish":{}}
    all_scores = set()
    for left,right in product(("x","y"),repeat=2):
        paths = ((g["root"]["a"][0],g["left"][left][0]),
                 (g["root"]["a"][1],g["right"][right][0]))
        outcomes = [(max(a.loss,b.loss),a.loss+b.loss,a.turnover+b.turnover,
                     a.cost+b.cost,max(a.break_even,b.break_even)) for a,b in paths]
        all_scores.add(tuple(max(col) for col in zip(*outcomes)))
    expected = {v for v in all_scores if not any(
        w != v and all(a<=b for a,b in zip(w,v)) for w in all_scores
    )}
    assert set(policy_frontier(g,{"finish"},g,"root",2,finish=True)[1]) == expected


def test_money_liquidation_and_limit_counterexamples():
    equity,k = 1000,20
    assert equity-k == (equity-20)-(k-20)
    assert (equity-40)-(k-20) == 960
    assert F("0.95")*100 == 95
    assert (1+F(1,10))**4 > 1+4*F(1,10)


def test_robust_grid_minimum_against_direct_integer_enumeration():
    for u in range(1,16):
        ok = [q for q in range(1,6) if 4*q >= u and u+2*q < 6*q and 2*q <= 10]
        found = minimum_exposure(u,1,2,4,0,6,10,5)
        assert (None if found is None else found[0]) == (min(ok) if ok else None)
