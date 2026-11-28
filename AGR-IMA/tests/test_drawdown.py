import pytest

from agr_ima_math.capital_ledger import Ledger
from agr_ima_math.drawdown import affine_segments, current_from_deficits, observations, validate_initial
from agr_ima_math.errors import ContractError


def test_peak_recovery_and_two_coordinate_identity():
    ledger = Ledger(100000, 100000, 0, (), (), 0, (), 0, 160000, 60000)
    assert current_from_deficits(60000, 0, 300) == 60300
    assert current_from_deficits(60000, 0, -70000) == 0
    path = (99000, 170000, 167000)
    result = observations(ledger, path)
    assert (result.peak, result.current, result.maximum) == (170000, 3000, 61000)
    assert affine_segments(ledger, path) == result
    validate_initial(ledger, 0, 60000)
    with pytest.raises(ContractError):
        validate_initial(ledger, 0, -1)
