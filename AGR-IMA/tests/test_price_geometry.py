import pytest

from agr_ima_math.errors import ContractError
from agr_ima_math.exact_units import Direction
from agr_ima_math.price_geometry import Outcome, PriceInterval, fixed_outcome, integral
from reference.geometry_reference import completed_legs, fixed_moves


def test_split_join_translate_and_flat_price_change():
    assert integral((PriceInterval(0, 10, 50), PriceInterval(10, 20, 50))) == 1000
    assert integral((PriceInterval(200, 220, 50),)) == 1000
    assert integral((PriceInterval(0, 10, 0),)) == 0
    with pytest.raises(ContractError):
        integral((PriceInterval(0, 1, 50), PriceInterval(2, 3, 50)))


def test_fixed_words_and_leg_reference():
    assert fixed_outcome(300, Direction.BUY) is Outcome.A
    assert fixed_outcome(0, Direction.SELL) is Outcome.A
    assert fixed_moves(300, 1, 4) == ("A",) * 4
    assert completed_legs((("BUY", 100, 0, -10), ("SELL", 50, 0, -10))) == -500
