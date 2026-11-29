from fractions import Fraction as F
import pytest
from reference.r14_partial_reserve import evaluate, neutral_reserve_bound, neutral_candidates

def test_common_entry_neutral():
    r=evaluate(1,F(1,2),200,200,F(1,5),F(1,5))
    assert (r.reserve,r.net,r.gross,r.wealth_change)==(0,F(1,2),F(11,10),0)
    assert neutral_reserve_bound(F(1,2),200,200)==0

def test_entry_advantage():
    r=evaluate(1,F(1,2),100,200,F(1,5),F(1,5),cost=2)
    assert (r.reserve,r.net,r.gross,r.wealth_change)==(18,F(1,2),F(11,10),-2)
    assert neutral_reserve_bound(F(1,2),100,200,cost=2)==48

def test_common_entry_reserve_requires_net_increase():
    r=evaluate(1,F(1,2),200,200,F(1,10),F(1,5))
    assert r.reserve==20 and r.net==F(3,5)
    with pytest.raises(ValueError):
        evaluate(1,F(1,2),200,200,F(1,5),F(1,5),cost=1)

def test_grid_and_cost_threshold():
    assert len(tuple(neutral_candidates(1,F(1,2),100,200,cost_per_lot=50)))==51
    assert len(tuple(neutral_candidates(1,F(1,2),100,200,cost_per_lot=51)))==1
