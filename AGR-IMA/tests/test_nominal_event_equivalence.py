from dataclasses import replace

import pytest

from agr_ima_math.capital_ledger import Ledger, Root
from agr_ima_math.cost_model import (
    ABSENT, REALIZED, Category, CheckpointKind, CostMode, Expense, ExpenseCheckpoint, ExpenseRecord,
)
from agr_ima_math.errors import ContractError
from agr_ima_math.exact_units import Direction
from agr_ima_math.phase_transition import Event, Phase, Reversal, next_reversal, transition
from agr_ima_math.position import Position, Role


def fixture(mode, prior):
    root = Root("two baskets test", "old active", synthetic=True)
    positions = (Position("m", Role.MAIN, Direction.BUY, 100, 0, 0, "old"),
                 Position("h", Role.COMPENSATION, Direction.SELL, 50, 1, 0, "old"))
    recognized = (("3:old:round_trip", 1000),) if prior else ()
    checkpoint = ExpenseCheckpoint(CheckpointKind.SYNTHETIC, "fixture", "old active", recognized)
    ledger = Ledger(100000, 100000, 0, recognized, (), 0, positions, 0, 100050, 1000,
                    expense_checkpoint=checkpoint, root=root)
    return Reversal(ledger, Phase.OLD_PAIR_ACTIVE, Direction.BUY, "old", "new", mode,
                    {"m", "h"}, {"old"})


def test_two_baskets_do_not_mix_costs_or_reset_capital():
    with pytest.raises(ContractError, match="prior round-trip"):
        fixture(CostMode.NOMINAL_ROUND_TRIP, False)
    for mode in CostMode:
        state = fixture(mode, True)
        state = transition(state, Event(Phase.OLD_COMPENSATION_CLOSED, -10, "h"))
        state = transition(state, Event(Phase.OLD_MAIN_CLOSED, -10, "m"))
        state = transition(state, Event(Phase.FLAT_CONFIRMED, -9))
        assert state.ledger.wealth == 98550
        a = Position("m2", Role.MAIN, Direction.SELL, 100, -9, -9, "new")
        h = Position("h2", Role.COMPENSATION, Direction.BUY, 96, -8, -8, "new")
        expenses = ((), ())
        if mode is CostMode.EVENT_ACCOUNTING:
            expenses = (
                (Expense("a", Category.OPENING_COMMISSION, 400, "fixture", "new", "m2-open", "m2"),),
                (Expense("b", Category.OPENING_COMMISSION, 784, "fixture", "new", "h2-open", "h2"),),
            )
        state = transition(state, Event(Phase.NEW_MAIN_OPENED, -9, a, expenses[0], event_id="m2-open"))
        state = transition(state, Event(Phase.NEW_COMPENSATION_OPENED, -8, h, expenses[1], event_id="h2-open"))
        state = transition(state, Event(Phase.NEW_PAIR_ACTIVE, -8))
        assert (state.ledger.wealth, state.ledger.accrued, state.ledger.deficit) == (97266, 2184, 2734)
        rolled = next_reversal(state, "third")
        assert rolled.ledger.accrued == 2184
        assert dict(rolled.ledger.recognized)["3:old:round_trip"] == 1000


def test_wrong_category_cannot_attest_existing_nominal_cost():
    old = fixture(CostMode.NOMINAL_ROUND_TRIP, True)
    wrong = Expense("round_trip", Category.OTHER, 1000, "fixture", "old", "wrong")
    altered = replace(old.ledger, expense_checkpoint=None,
                      expense_history=(ExpenseRecord(wrong, ABSENT, REALIZED),))
    with pytest.raises(ContractError, match="prior round-trip"):
        replace(old, ledger=altered)
