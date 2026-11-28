import pytest

from agr_ima_math.capital_ledger import Ledger
from agr_ima_math.cost_model import CostMode
from agr_ima_math.errors import ContractError
from agr_ima_math.exact_units import Direction
from agr_ima_math.phase_transition import Event, Phase, Reversal, next_reversal, transition
from agr_ima_math.position import Position, Role, exposure


def test_full_reversal_is_atomic_and_preserves_book_history():
    positions = (
        Position("m", Role.MAIN, Direction.BUY, 100, 0, 0, "old"),
        Position("h", Role.COMPENSATION, Direction.SELL, 50, 0, 0, "old"),
    )
    ledger = Ledger(100000, 100000, 0, (), (), 0, positions, 0, 100000, 0)
    state = Reversal(ledger, Phase.OLD_PAIR_ACTIVE, Direction.BUY, "old", "new",
                     CostMode.NOMINAL_ROUND_TRIP, {"m", "h"}, {"old"})
    with pytest.raises(ContractError):
        transition(state, Event(Phase.OLD_MAIN_CLOSED, -10, "m"))
    assert state.ledger is ledger
    state = transition(state, Event(Phase.OLD_COMPENSATION_CLOSED, -10, "h"))
    assert (state.ledger.realized, state.ledger.wealth) == (500, 99500)
    with pytest.raises(ContractError):
        transition(state, Event(Phase.OLD_COMPENSATION_CLOSED, -10, "h"))
    state = transition(state, Event(Phase.OLD_MAIN_CLOSED, -10, "m"))
    new_main = Position("m2", Role.MAIN, Direction.SELL, 100, -9, -9, "new")
    with pytest.raises(ContractError):
        transition(state, Event(Phase.NEW_MAIN_OPENED, -9, new_main))
    state = transition(state, Event(Phase.FLAT_CONFIRMED, -9))
    assert state.ledger.wealth == 99500
    state = transition(state, Event(Phase.NEW_MAIN_OPENED, -9, new_main))
    new_hedge = Position("h2", Role.COMPENSATION, Direction.BUY, 60, -8, -8, "new")
    state = transition(state, Event(Phase.NEW_COMPENSATION_OPENED, -8, new_hedge))
    assert exposure(state.ledger.positions) == (-40, 160)
    state = transition(state, Event(Phase.NEW_PAIR_ACTIVE, -8))
    assert (state.ledger.wealth, state.ledger.drawdown) == (98360, 1640)
    assert next_reversal(state, "third").ledger is state.ledger
