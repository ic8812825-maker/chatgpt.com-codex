import pytest

from agr_ima_math.errors import ContractError
from agr_ima_math.exact_units import Direction
from agr_ima_math.lot_space import LotPair, all_pairs
from agr_ima_math.nominal_transition import nominal_transition
from agr_ima_math.price_geometry import Model, Outcome


def test_nominal_extrema_and_fixed_guard():
    def branch(pair, outcome):
        return nominal_transition(0, pair, outcome, model=Model.ABSTRACT_AF)
    pairs = all_pairs()
    assert min(branch(p, Outcome.A).deficit for p in pairs) == 1496
    assert min(branch(p, Outcome.A).deficit for p in pairs if p.nominal_cost < 300 * p.net) == 2384
    assert max(branch(p, Outcome.F).wealth_delta for p in pairs) == 28800
    with pytest.raises(ContractError):
        nominal_transition(0, LotPair(150, 50), Outcome.F, model=Model.FIXED,
                           anchor=300, direction=Direction.BUY)
