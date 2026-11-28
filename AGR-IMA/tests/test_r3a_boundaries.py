import pytest

from agr_ima_math.be_model import Mode, Reach, nominal_be, solve
from agr_ima_math.capital_ledger import Ledger
from agr_ima_math.drawdown import validate_initial
from agr_ima_math.errors import ContractError
from agr_ima_math.lot_space import LotPair, cheapest_pair


@pytest.mark.parametrize("u", (-46720, -4768, -1, 0, 1, 800, 1535, 1536, 28799, 28800, 46720))
def test_strict_be_boundaries_on_exact_grid(u):
    for q in (1, 4, 50, 100):
        pair = cheapest_pair(q)
        _, adverse = nominal_be(u, pair, Mode.BE_FULL_ADVERSE_SEGMENT)
        assert adverse[1].below() == (u + pair.nominal_cost < 300*q)
    assert solve(u, 0).reach is (Reach.UNREACHABLE if u > 0 else Reach.ALREADY_REACHED)


@pytest.mark.parametrize("d", (-1, 0, 1, 11728, 24640, 60000, 60001))
def test_initial_drawdown_keeps_explicit_coordinate(d):
    if d < 0:
        with pytest.raises(ContractError):
            Ledger(1000, 1000, 0, (), (), 0, (), 0, 1000 + d, 0)
    else:
        ledger = Ledger(1000, 1000, 0, (), (), 0, (), 0, 1000 + d, d)
        validate_initial(ledger, 0, d)
        assert ledger.drawdown == d and ledger.maximum_drawdown == d
