from fractions import Fraction

import pytest

from agr_ima_math.errors import ContractError
from agr_ima_math.exact_units import exact, lot_units, nonnegative, strict_ratio


def test_numeric_types_and_strict_boundary():
    assert exact(Fraction(1, 3)) == Fraction(1, 3)
    for bad in (True, 1.0, "1"):
        with pytest.raises(ContractError):
            exact(bad)
    for bad in (0, -1):
        with pytest.raises(ContractError):
            lot_units(bad)
    with pytest.raises(ContractError):
        nonnegative(-1)
    assert strict_ratio(59999, 100)
    assert not strict_ratio(60000, 100)
    assert not strict_ratio(60001, 100)
