from dataclasses import replace

from agr_ima_math.be_model import Mode
from agr_ima_math.capital_ledger import Ledger
from agr_ima_math.capital_state import CapitalState
from agr_ima_math.cost_model import CostMode
from agr_ima_math.eligibility import Scenario, Status, StressPolicy, assess
from agr_ima_math.exact_units import Direction
from agr_ima_math.lot_space import LotPair
from agr_ima_math.phase_transition import Phase, Reversal
from agr_ima_math.price_geometry import Model, Outcome


def test_fixed_f_separates_unreachable_a_from_explicit_stress():
    ledger = Ledger(100000, 100000, 0, (), (), 0, (), 0, 100000, 0)
    phase = Reversal(ledger, Phase.FLAT_CONFIRMED, Direction.SELL, "old", "new",
                     CostMode.NOMINAL_ROUND_TRIP, set(), {"old"})
    state = CapitalState(phase, Model.FIXED, 0)
    pair = LotPair(150, 50)
    args = dict(deficit_cap=None, drawdown_cap=10000)
    adverse = Mode.BE_FULL_ADVERSE_SEGMENT
    reachable = assess(state, pair, adverse, drawdown_policy=StressPolicy.REACHABLE_ONLY, **args)
    legacy = assess(state, pair, adverse, **args)
    explicit = assess(state, pair, Mode.BE_OPEN_ONLY,
                      drawdown_policy=StressPolicy.EXPLICIT_HYPOTHETICAL_STRESS,
                      drawdown_hypothetical=(Outcome.A,), **args)
    assert reachable.reachable_outcomes == (Outcome.F,)
    assert reachable.be_test_outcomes == (Scenario.OPEN, Scenario.A)
    assert reachable.status is Status.ELIGIBLE
    assert legacy.status is explicit.status is Status.INELIGIBLE
    assert legacy.failed_scenario is explicit.failed_scenario is Scenario.A
    assert explicit.be_test_outcomes == (Scenario.OPEN,)
    abstract = assess(replace(state, model=Model.ABSTRACT_AF), pair,
                      Mode.BE_FULL_BIDIRECTIONAL_STRESS, **args)
    assert abstract.reachable_outcomes == (Outcome.A, Outcome.F)
    fixed_a = replace(state, reversal=replace(phase, old_direction=Direction.BUY))
    assert assess(fixed_a, pair, Mode.BE_OPEN_ONLY, **args).reachable_outcomes == (Outcome.A,)
