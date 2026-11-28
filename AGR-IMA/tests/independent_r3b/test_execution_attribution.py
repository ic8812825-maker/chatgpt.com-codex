import pytest

from agr_ima_math.capital_events import apply_event
from agr_ima_math.capital_ledger import Ledger, Root
from agr_ima_math.cost_model import Category, CostMode, Expense
from agr_ima_math.errors import ContractError
from agr_ima_math.exact_units import Direction
from agr_ima_math.phase_transition import Event, Phase, Reversal
from agr_ima_math.position import Position, Role


def snapshot():
    legs = (Position("m", Role.MAIN, Direction.BUY, 100, 0, 0, "old"),
            Position("h", Role.COMPENSATION, Direction.SELL, 50, 0, 0, "old"))
    ledger = Ledger(1000, 1000, 0, (), (), 0, legs, 0, 1000, 0,
                    root=Root("R3B fixture", "before fill", synthetic=True))
    return Reversal(ledger, Phase.OLD_PAIR_ACTIVE, Direction.BUY, "old", "new",
                    CostMode.EVENT_ACCOUNTING, {"m", "h"}, {"old"})


def close(fill, amounts):
    expenses = tuple(Expense(str(i), category, amount, "fixture", "old", "close", "h", True)
                     for i, (category, amount) in enumerate(amounts))
    return Event(Phase.OLD_COMPENSATION_CLOSED, 0, "h", expenses, event_id="close", fill_price=fill)


@pytest.mark.parametrize("amount", (0, 1, 99, 100, 101, 200, 10000))
def test_embedded_amount_bound_and_zero_cash(amount):
    before = snapshot()
    event = close(2, ((Category.SLIPPAGE, amount),))
    if amount > 100:
        with pytest.raises(ContractError, match="execution loss"):
            apply_event(before, event)
        assert before.ledger.wealth == 1000 and before.ledger.expense_history == ()
    else:
        receipt = apply_event(before, event)
        assert receipt.execution_adjustment == receipt.actual_equity == receipt.actual_wealth == -100
        assert receipt.cash_expenses == 0
        assert receipt.embedded_attribution == amount
        assert receipt.unexplained_execution == -100 + amount
        assert set(dict(receipt.after.ledger.recognized).values()) == {0}


def test_multiple_categories_share_the_same_budget():
    before = snapshot()
    receipt = apply_event(before, close(2, ((Category.CLOSING_SPREAD, 40), (Category.SLIPPAGE, 60))))
    assert receipt.embedded_attribution == 100 and receipt.unexplained_execution == 0
    with pytest.raises(ContractError, match="execution loss"):
        apply_event(before, close(2, ((Category.CLOSING_SPREAD, 60), (Category.SLIPPAGE, 60))))


@pytest.mark.parametrize("fill,adjustment", ((-2, 100), (0, 0)))
def test_favorable_and_equal_fill_have_no_adverse_attribution(fill, adjustment):
    before = snapshot()
    receipt = apply_event(before, close(fill, ((Category.SLIPPAGE, 0),)))
    assert receipt.actual_wealth == receipt.unexplained_execution == adjustment
    with pytest.raises(ContractError, match="execution loss"):
        apply_event(before, close(fill, ((Category.SLIPPAGE, 1),)))
