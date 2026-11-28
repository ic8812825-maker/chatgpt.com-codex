from fractions import Fraction

import pytest

from reference.ir_asymmetric_geometry import first_passage
from reference.ir_global_optimizer import State, frontier, violations
from reference.ir_viability_kernel import levels, recovery_levels, summable_action
from reference.irb_adaptive_geometry import after_adverse, hit, reachable
from reference.irb_causal_viability import kernel
from reference.irb_discrete_geometry import TICKS, favorable_distance, pairs, strict_be
from reference.irb_funding_ledger import prefix_deficits
from reference.irb_independent_irl import certificate
from reference.irb_interphase_optimizer import trajectory
from reference.irb_minimum_loss import minimum_loss
from reference.irb_multistep_recovery import recovery_paths
from reference.irb_partial_reversal import resize
from reference.irb_robust_bounds import loss_interval, robust
from reference.irb_survival_horizon import optimal_route


@pytest.mark.parametrize("tick", TICKS)
def test_discrete_minimum_against_full_pair_enumeration(tick):
    alternatives = []
    for m, h in pairs():
        q, cost = m-h, 4*(m+h)+400
        liquidity = 46720+cost
        # tick divides 600 exactly on this declared grid.
        if liquidity <= q*(600-2*tick):
            alternatives.append(cost+q*tick)
    result = minimum_loss(46720, tick, budget=25000)
    assert result.loss == min(alternatives)
    assert result.gain >= 46720


@pytest.mark.parametrize("signed,expected", ((597, True), (599, True), (600, False), (601, False)))
def test_strict_grid_bounds(signed, expected):
    assert strict_be(signed, 1) is expected
    assert not strict_be(Fraction(59999, 100), 1)
    assert favorable_distance(46720, 1200, 100, 1) == 480
    assert strict_be(599, 2) is False


def test_find_least_loss_and_be_blocked_next_state():
    action = minimum_loss(46720, 1, budget=25000)
    assert (action.main, action.hedge, action.loss, action.favorable) == (130, 50, 1200, 598)
    assert minimum_loss(46720, 1, budget=200) is None
    assert minimum_loss(59215, 1, budget=25000) is None


def test_strict_greedy_counterexample():
    cheap = minimum_loss(0, 1, budget=2200)
    assert cheap.loss == 1050
    assert minimum_loss(1050, 1, budget=1150, prior=1050, strict_decrease=True) is None
    actual = optimal_route(0, 2110, 1, 2, mode="A", require_reentry=False)
    assert actual is not None and actual[1][0].loss > actual[1][1].loss


def test_fractional_lots_and_external_pair_predicate():
    row = (150, Fraction(101, 2), 1, 600, 1202, Fraction(2603, 2), 58498)
    assert violations(State(0, 0, 10000), row) == ("lot_grid",)
    found = frontier(State(0, 0, 10000), reachable_f=lambda a: a[:2] == (101, 51))
    assert found and all(a[:2] == (101, 51) for a in found)


def test_invalid_depth_and_float_paths():
    with pytest.raises(ValueError):
        list(levels((0,), lambda _: (), lambda *_: (), -1))
    with pytest.raises(ValueError):
        list(recovery_levels((0,), (0,), lambda _: (), lambda *_: (), -1, guaranteed=True))
    with pytest.raises(TypeError):
        summable_action(0.1, 200)
    with pytest.raises(TypeError):
        first_passage((0, 0.1), 0, 1, 1, 2)


def test_mirror_translation_gaps_and_corridor():
    a = hit((0, -3, 10), 0, 1, 1, 4)
    b = hit((100, 103, 90), 100, -1, 1, 4)
    assert (a.branch, a.boundary, a.observed) == ("A", -1, -3)
    assert (b.branch, b.boundary, b.observed) == ("A", 101, 103)
    assert after_adverse(a, 1) == (-3, -1)
    assert reachable(0, 1, 1, 4, -2, 3) == ("A",)
    assert hit((0, 0, 0), 0, 1, 1, 4) is None


def test_exact_infinite_envelope_at_boundary():
    u, b, loss, cost, da, df = certificate(59800, 200, 100, Fraction(1,2), Fraction(1,2), 100)
    assert u+b == 60000 and u+loss < 60000
    assert cost+100*da == loss and 100*df-cost == u


def test_funding_and_partial_transfer():
    assert list(prefix_deficits(100, ((10, ()), (10, (("f",20,0,0),))))) == [(10,110),(20,100)]
    with pytest.raises(ValueError):
        list(prefix_deficits(0, ((1, (("f",1,0,0),)), (1, (("f",1,0,0),)))))
    assert resize({"m":150,"h":-50}, {"m":40,"h":-50}, ticket=2, unit_fee=1)[1:] == (-10,90)
    assert list(trajectory(1000, 900, 100, 0, 1000, ((50,0,100,0,0,0),))) == [
        (1000,0,1000,1000,0,0)
    ]


def test_causality_terminals_and_multistep():
    a = lambda s: (0,) if s == "root" else ()
    o = lambda s, _: ("root","goal")
    assert "root" in list(kernel(("root","goal"), ("goal",), a, o, 1, objective="possible"))[-1][0]
    assert "root" not in list(kernel(("root","goal"), ("goal",), a, o, 1, objective="guaranteed"))[-1][0]
    path = tuple(recovery_paths(10, lambda u: (("F", -5, 2),), 2))
    assert path == ((2, 4, ("F","F")),)


def test_robust_budget_and_strict_prior():
    assert loss_interval(1200,80,1,5,15) == (1200,1300)
    assert robust(1200,100,46720,1300,1300,1301,1,(1,0,0),strict=True)
    assert not robust(1200,100,46720,1300,1300,1300,1,(1,0,0),strict=True)


def test_control_grid_finite_budget_classification():
    deficits = (0,800,1535,1536,2384,4768,7136,10000,16624,20000,25000,28799,
                28800,35360,46720,50000,60000,100000)
    budgets = (200,1000,1200,1300,2500,5000,10000,18000,25000,40000,60000,100000)
    horizons = (1,2,3,4,5,6,10,20,50,100,1000)
    for initial in deficits:
        u, sums = initial, [0]
        while True:
            actual = minimum_loss(u, 1, budget=100000)
            if u > 58600:
                assert actual is None
                break
            q = max(50, (u+800+593)//594)
            expected = 800+5*q
            assert actual.loss == expected and actual.main-actual.hedge == q
            sums.append(sums[-1]+expected)
            u += expected
        for budget in budgets:
            available = max(i for i, consumed in enumerate(sums) if consumed <= budget)
            for horizon in horizons:
                # Reserve a separate potential F entry after the A prefix.
                required = sums[horizon+1] if horizon+1 < len(sums) else None
                assert (required is not None and required <= budget) == (available > horizon)
