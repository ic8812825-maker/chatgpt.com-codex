from dataclasses import replace
from fractions import Fraction

import pytest

from agr_ima_math.be_model import Mode, nominal_be, solve
from agr_ima_math.capital_ledger import Ledger
from agr_ima_math.cost_model import (
    ABSENT, ESTIMATED, REALIZED, RELEASED, Category, Expense, ExpenseRecord, replay_expense_history,
)
from agr_ima_math.errors import ContractError
from agr_ima_math.lot_space import LotPair


def test_expense_terminal_keys_and_valuation_relief():
    quote = Expense("q", Category.CLOSING_COMMISSION, 40, "fixture", "basket", "estimate")
    first = ExpenseRecord(quote, ABSENT, ESTIMATED)
    for actual in (0, 20, 40, 60):
        item = replace(quote, event="close", amount=actual, reason="waived" if not actual else None)
        second = ExpenseRecord(item, ESTIMATED, REALIZED, 40)
        result = replay_expense_history((first, second))
        assert result.recognized == {quote.key: actual} and not result.pending
    terminal = ExpenseRecord(replace(quote, event="release", amount=0, reason="cancelled"),
                             ESTIMATED, RELEASED, 40)
    result = replay_expense_history((first, terminal))
    assert not result.recognized and not result.pending
    with pytest.raises(ContractError):
        replay_expense_history((first, terminal, replace(first, expense=replace(quote, event="reuse"))))
    with pytest.raises(ContractError):
        replay_expense_history((first, replace(terminal, expense=replace(terminal.expense, basket="other"))))


def test_exact_threshold_grid_and_negative_deficit():
    for n in (59999, 60000, 60001):
        result = solve(n, 100)
        assert result.signed == Fraction(n, 100)
        assert result.below() == (n < 60000)
        assert not solve(n, 100, 1).below()
    pair = LotPair(150, 50)
    for u in (-46720, -4768, 0, 800, 1535, 1536, 28799, 28800, 46720):
        aggregate = nominal_be(u, pair, Mode.BE_FULL_ADVERSE_SEGMENT)[-1][1]
        assert aggregate.below() == (u < 28800)
        for d in (0, 11728, 24640, 59999, 60000, 60001):
            wealth = 100000-u
            snapshot = Ledger(100000, wealth, 0, (), (), 0, (), 0, wealth+d, d)
            assert (snapshot.deficit, snapshot.drawdown) == (u, d)
