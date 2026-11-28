from dataclasses import replace

import pytest

from agr_ima_math.capital_ledger import Ledger
from agr_ima_math.errors import ContractError


def test_initial_coordinates_and_reserve_round_trip():
    ledger = Ledger(1000, 1000, 40, (("paid", 10),), (("due", 5),), 0, (), 0, 1050, 25)
    assert (ledger.balance, ledger.equity, ledger.wealth, ledger.deficit) == (1030, 1030, 1025, -25)
    assert ledger.equity_deficit == -30
    moved = ledger.with_reserve(70)
    assert (moved.available_balance, moved.wealth) == (960, 1025)
    assert moved.with_reserve(0) == ledger
    with pytest.raises(ContractError):
        replace(ledger, peak=1024)
    with pytest.raises(ContractError):
        replace(ledger, maximum_drawdown=24)
