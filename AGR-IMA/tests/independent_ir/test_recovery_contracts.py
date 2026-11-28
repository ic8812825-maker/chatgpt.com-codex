from fractions import Fraction

import pytest

from reference.ir_asymmetric_geometry import first_passage, nominal_rows
from reference.ir_exposure_optimizer import outcome
from reference.ir_funding_reference import deficit_after
from reference.ir_global_optimizer import State, violations
from reference.ir_interphase_reference import valuations
from reference.ir_viability_kernel import levels, recovery_levels, summable_action


DEFICITS = (0, 800, 1535, 1536, 2384, 4768, 7136, 10000, 16624, 20000, 25000,
            28799, 28800, 35360, 46720, 60000, 100000)
BUDGETS = (2500, 5000, 10000, 18000, 25000, 40000, 60000, 100000)
HORIZONS = (1, 2, 3, 4, 5, 6, 10, 20, 50, 100, 1000)


def test_reduced_geometry_grid_and_directional_thresholds():
    rows = list(nominal_rows())
    assert len(rows) == 22500
    assert len(set(rows)) == len(rows)
    assert outcome(150, 50, 1, 599) == (100, 200, 1200, 1300, 58700)
    assert first_passage((0, 5, -2, 600), 0, 1, 1, 599) == "A"
    assert first_passage((0, 5, 599, -2), 0, 1, 1, 599) == "F"
    assert first_passage((0, 0, 0), 0, 1, 1, 599) is None
    assert first_passage((0, 2, -599), 0, -1, 1, 599) == "A"


@pytest.mark.parametrize("u", DEFICITS)
@pytest.mark.parametrize("budget", BUDGETS)
def test_dynamic_envelope_and_cash_certificate(u, budget):
    for horizon in HORIZONS:
        if u + budget > 60000:
            with pytest.raises(ValueError):
                summable_action(u, budget)
            continue
        remaining = Fraction(budget, 2**(horizon-1))
        deficit = u + budget - remaining
        action = summable_action(deficit, remaining)
        assert action.loss == remaining/2
        assert action.cost + 100*action.adverse_distance == action.loss
        assert 100*action.favorable_distance - action.cost == deficit
        assert deficit + action.loss < 60000
        assert deficit + action.loss + remaining/2 == u + budget


def test_geometry_be_and_budget_fail_independently():
    row = (150, 50, 1, 599, 1200, 1300, 58700)
    assert violations(State(46720, 0, 1300), row) == ()
    assert violations(State(46720, 0, 1299), row) == ("budget",)
    assert violations(State(46720, 0, 1300), row, reachable_f=False) == ("geometry",)
    assert "AGGREGATE_BE" in violations(State(58700, 0, 1300), row)
    assert "drawdown" in violations(State(46720, 100, 1300), row, drawdown_cap=1399)


def test_cost_floor_and_phase_ledger():
    assert outcome(100, 99, Fraction(1, 2**20), 9600)[3] > 1196
    assert list(valuations((1000, 980), ((150, -10, 5, 3, -20),))) == [(-498, -498)]
    assert deficit_after(100, 25, (("fill", 15, 5, 2),)) == 107
    with pytest.raises(ValueError):
        deficit_after(100, 25, (("fill", 15, 5, 2), ("fill", 1, 0, 0)))


def test_causal_quantifier_and_terminal_distinction():
    graph = {"root": ("root", "goal"), "goal": ()}
    actions = lambda state: ("active",) if graph[state] else ()
    outcomes = lambda state, action: graph[state]
    assert tuple(levels(graph, actions, outcomes, 2))[-1] == frozenset()
    assert "root" in tuple(recovery_levels(
        graph, {"goal"}, actions, outcomes, 2, guaranteed=False,
    ))[-1]
    assert "root" not in tuple(recovery_levels(
        graph, {"goal"}, actions, outcomes, 2, guaranteed=True,
    ))[-1]
