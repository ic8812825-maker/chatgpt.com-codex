from dataclasses import replace

import pytest

from agr_ima_math.capital_ledger import Ledger, Root

from agr_ima_math.cost_model import Category, ABSENT, ESTIMATED, REALIZED, CostMode, Expense, ExpenseRecord, nominal_expense
from agr_ima_math.errors import ContractError
from agr_ima_math.exact_units import Direction
from agr_ima_math.phase_transition import Event, Phase, Reversal, next_reversal, transition
from agr_ima_math.position import Position, Role, exposure


ROOT = Root("phase fixture", "start", synthetic=True)


def test_full_reversal_is_atomic_and_preserves_book_history():
    positions = (
        Position("m", Role.MAIN, Direction.BUY, 100, 0, 0, "old"),
        Position("h", Role.COMPENSATION, Direction.SELL, 50, 0, 0, "old"),
    )
    from agr_ima_math.lot_space import LotPair

    posted = nominal_expense(LotPair(100, 50), "old", "opening archive")
    ledger = Ledger(100000, 101000, 0, ((posted.key, 1000),), (), 0, positions, 0,
                    100000, 0, (ExpenseRecord(posted, ABSENT, REALIZED),), root=ROOT)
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
    assert next_reversal(state, "third").ledger.wealth == state.ledger.wealth


def test_closed_leg_cannot_leave_a_scoped_liquidation_charge():
    positions = (
        Position("m", Role.MAIN, Direction.BUY, 100, 0, 0, "old"),
        Position("h", Role.COMPENSATION, Direction.SELL, 50, 0, 0, "old"),
    )
    quote = Expense("hedge_fee", Category.CLOSING_COMMISSION, 40, "quote",
                    "old", "previous", "h")
    ledger = Ledger(1000, 1000, 0, (), ((quote.key, 40),), 0, positions, 0, 1000, 40,
                    (ExpenseRecord(quote, ABSENT, ESTIMATED),), root=ROOT)
    state = Reversal(ledger, Phase.OLD_PAIR_ACTIVE, Direction.BUY, "old", "new",
                     CostMode.EVENT_ACCOUNTING, {"m", "h"}, {"old"})
    with pytest.raises(ContractError, match="active owner"):
        transition(state, Event(Phase.OLD_COMPENSATION_CLOSED, 0, "h"))
    actual = replace(quote, amount=45, event=Phase.OLD_COMPENSATION_CLOSED.value)
    after = transition(state, Event(Phase.OLD_COMPENSATION_CLOSED, 0, "h", (actual,), event_id=actual.event))
    assert after.ledger.wealth == 955
    assert after.ledger.expense_history[-1] == ExpenseRecord(actual, ESTIMATED, REALIZED, 40)
    assert not after.ledger.pending and state.ledger.wealth == 960
    with pytest.raises(ContractError):
        transition(state, "not an event")
