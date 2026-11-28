from agr_ima_math.be_model import Mode
from agr_ima_math.capital_ledger import Ledger
from agr_ima_math.capital_state import CapitalState
from agr_ima_math.cost_model import CostMode
from agr_ima_math.eligibility import Status, assess
from agr_ima_math.exact_units import Direction
from agr_ima_math.lot_space import LotPair, cheapest_pair
from agr_ima_math.phase_transition import Phase, Reversal
from agr_ima_math.price_geometry import Model


def make_state(deficit, drawdown, model=Model.ABSTRACT_AF, mode=CostMode.NOMINAL_ROUND_TRIP):
    wealth = 100000 - deficit
    ledger = Ledger(100000, wealth, 0, (), (), 0, (), 0, wealth + drawdown, drawdown)
    phase = Reversal(ledger, Phase.FLAT_CONFIRMED, Direction.SELL, "old", "new",
                     mode, set(), {"old"})
    return CapitalState(phase, model, 0)


def test_explicit_statuses_and_empty_set():
    def decision(state, pair):
        return assess(state, pair, Mode.BE_FULL_ADVERSE_SEGMENT, deficit_cap=None, drawdown_cap=60000)
    pair = LotPair(150, 50)
    state = make_state(0, 0)
    assert decision(state, pair).status is Status.ELIGIBLE
    assert state.ledger.deficit == 0 and state.ledger.accrued == 0
    assert decision(make_state(0, 60000, Model.FIXED), pair).status is Status.INELIGIBLE
    assert decision(make_state(0, 0, Model.INTRASEGMENT), pair).status is Status.UNSUPPORTED_MODEL
    assert decision(make_state(0, 0, mode=CostMode.EVENT_ACCOUNTING), pair).status is Status.INSUFFICIENT_INFORMATION
    assert decision(None, pair).status is Status.INVALID_STATE
    assert all(decision(make_state(28800, 0), cheapest_pair(q)).status is Status.INELIGIBLE
               for q in range(1, 101))
