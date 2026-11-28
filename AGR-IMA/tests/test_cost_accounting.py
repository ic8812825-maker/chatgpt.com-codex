import pytest

from agr_ima_math.capital_ledger import Ledger, Root
from agr_ima_math.cost_model import ABSENT, ESTIMATED, Category, CostMode, Expense, ExpenseRecord, attribute, expense_batch
from agr_ima_math.errors import ContractError


def test_pending_becomes_actual_once():
    cost = Expense("unit", Category.CLOSING_COMMISSION, 45, "source", "b", "close")
    quote = Expense("unit", Category.CLOSING_COMMISSION, 40, "quote", "b", "quote")
    ledger = Ledger(1000, 1000, 0, (), ((cost.key, 40),), 0, (), 0, 1000, 40,
                    (ExpenseRecord(quote, ABSENT, ESTIMATED),))
    args = dict(event="close", basket="b")
    replay, records = expense_batch(ledger, CostMode.EVENT_ACCOUNTING, (cost,), **args)
    after = Ledger(1000, 1000, 0, tuple(replay.recognized.items()), tuple(replay.pending.items()),
                   0, (), 0, 1000, 45, (*ledger.expense_history, *records),
                   root=Root("cost fixture", "after", synthetic=True))
    assert after.wealth - ledger.wealth == -5
    with pytest.raises(ContractError):
        attribute(after, CostMode.EVENT_ACCOUNTING, (cost,), **args)


def test_embedded_spread_posts_zero_and_foreign_basket_is_rejected():
    ledger = Ledger(1000, 1000, 0, (), (), 0, (), 0, 1000, 0)
    cost = Expense("s", Category.OPENING_SPREAD, 30, "price", "b", "open", embedded_in_price=True)
    recognized, _ = attribute(ledger, CostMode.EVENT_ACCOUNTING, (cost,), event="open", basket="b")
    assert recognized == ((cost.key, 0),)
    with pytest.raises(ContractError):
        attribute(ledger, CostMode.EVENT_ACCOUNTING, (cost,), event="open", basket="x")
