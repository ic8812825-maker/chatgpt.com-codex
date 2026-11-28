from agr_ima_math.capital_ledger import Ledger, Root
from agr_ima_math.conservation import account_delta, agrees_with_integral
from agr_ima_math.exact_units import Direction
from agr_ima_math.cost_model import Category, CostMode, Expense, expense_batch
from agr_ima_math.position import Position, Role


def test_realization_and_commuting_accounting_entries():
    p = Position("x", Role.COMPENSATION, Direction.SELL, 50, 0, -10, "old")
    before = Ledger(10000, 10000, 0, (), (), 0, (p,), -10, 10500, 0)
    expenses = tuple(Expense(k, Category.OTHER, v, "fixture", "old", "close")
                     for k, v in (("a", 3), ("b", 5)))
    def booked(items):
        replay, records = expense_batch(before, CostMode.EVENT_ACCOUNTING, items,
                                        event="close", basket="old")
        return Ledger(10000, 10000, 500, tuple(replay.recognized.items()), (), 0, (), -10,
                      10500, 8, records, root=Root("conservation fixture", "after", synthetic=True))
    after = booked(expenses)
    reverse = booked(reversed(expenses))
    assert agrees_with_integral(before, after, 0)
    assert account_delta(before, after).wealth == -8
    assert after.wealth == reverse.wealth
