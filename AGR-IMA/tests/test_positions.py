from fractions import Fraction

import pytest

from agr_ima_math.errors import ContractError
from agr_ima_math.exact_units import Direction
from agr_ima_math.position import Position, Role, exposure, value


def test_individual_marks_and_mirror():
    main = Position("m", Role.MAIN, Direction.BUY, 100, 2, 5, "b")
    hedge = Position("h", Role.COMPENSATION, Direction.SELL, 50, 4, 5, "b")
    assert value((main, hedge), 5) == 250
    assert exposure((main, hedge)) == (50, 150)
    assert main.value_at(2) == 0
    mirrored = Position("x", Role.MAIN, Direction.SELL, 100, -2, -5, "r")
    assert mirrored.value_at(Fraction(-5)) == main.value_at(5)
    assert value((), 5) == 0
    with pytest.raises(ContractError):
        value((main, main), 5)
