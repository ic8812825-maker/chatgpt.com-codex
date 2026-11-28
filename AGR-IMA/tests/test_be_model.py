from fractions import Fraction

import pytest

from agr_ima_math.be_model import Basis, Mode, Reach, for_basis, nominal_be, solve
from agr_ima_math.capital_ledger import Ledger
from agr_ima_math.lot_space import LotPair
from agr_ima_math.errors import ContractError
from reference.be_reference import grid_reaches, target_at


def test_rational_modes_and_exact_thresholds():
    pair = LotPair(150, 50)
    for deficit in (-1, 0, 800, 1535, 1536, 28799, 28800, 46720):
        open_result, adverse = nominal_be(deficit, pair, Mode.BE_FULL_ADVERSE_SEGMENT)
        assert open_result[1].signed == target_at(-deficit - 1200, -deficit - 1100, 0)
        assert adverse[1].below() == (deficit <= 28799)
    assert solve(59999, 100).distance == Fraction(59999, 100)
    assert not solve(59999, 100, 1).below()
    assert grid_reaches(-59999, 100, 0, 600) == 600
    assert not solve(60000, 100).below()
    assert not solve(60001, 100).below()
    assert solve(1, 0).reach is Reach.UNREACHABLE
    assert solve(-1, 0).reach is Reach.ALREADY_REACHED
    own, aggregate = nominal_be(1184, LotPair(100, 96), Mode.BE_OPEN_ONLY, cost_already_in_deficit=True)[0]
    assert own.signed == aggregate.signed == 296


def test_four_monetary_bases():
    ledger = Ledger(1000, 1000, 0, (), (), 0, (), 0, 1040, 40)
    assert for_basis(ledger, Basis.OWN_BE, 4, own_result=-20).signed == 5
    assert for_basis(ledger, Basis.AGGREGATE_BE, 4).signed == 0
    assert for_basis(ledger, Basis.CYCLE_BE, 4, cycle_base=1012).signed == 3
    assert for_basis(ledger, Basis.PEAK_RECOVERY_BE, 4).signed == 10


def test_nominal_be_rejects_invalid_pair():
    with pytest.raises(ContractError):
        nominal_be(0, (100, 50), Mode.BE_OPEN_ONLY)
