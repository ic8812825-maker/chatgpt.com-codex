import pytest

from agr_ima_math.errors import ContractError
from agr_ima_math.lot_space import LotPair, all_pairs, cheapest_pair


def test_complete_grid_and_representatives():
    pairs = all_pairs()
    assert len(set(pairs)) == 3825
    assert (min(p.net for p in pairs), max(p.net for p in pairs)) == (1, 100)
    assert (min(p.gross for p in pairs), max(p.gross for p in pairs)) == (150, 299)
    for net in range(1, 101):
        cheapest = cheapest_pair(net)
        assert cheapest.nominal_cost == min(p.nominal_cost for p in pairs if p.net == net)
    assert cheapest_pair(50).nominal_cost == 1000
    for args in ((99, 50), (151, 50), (100, 100), (100, 49)):
        with pytest.raises(ContractError):
            LotPair(*args)
