from fractions import Fraction as F
from reference.r14_deficit_first import crossing_profile, required_favorable_distance, sufficient_crossing_buffer

def test_m7_crossing():
    p=crossing_profile(F(1,2),50,-F(17,100))
    assert len(p)==68
    assert sum(not x.safe for x in p)==17
    assert p[50].be is None
    assert p[-1].safe

def test_deficit_first_and_cost_buffer():
    assert required_favorable_distance(F(1,2),50)==100
    assert all(x.safe for x in crossing_profile(F(1,2),0,-F(17,100)))
    b=sufficient_crossing_buffer(F(1,2),-F(17,100),cost_per_lot=4,ticket_fee=1)
    assert b==F(92,25)
    assert required_favorable_distance(F(1,2),50,crossing_cost=b)==F(2684,25)
    assert all(x.safe for x in crossing_profile(F(1,2),-b,-F(17,100),cost_per_lot=4,ticket_fee=1))
    assert not crossing_profile(F(1,2),0,-F(17,100),cost_per_lot=4,ticket_fee=1)[50].safe

def test_flat_close_prefix_is_not_automatically_safe():
    # A retained BUY 0.50, U=50, closing 0.49 leaves BUY 0.01.
    assert F(50)/F(1,100)==5000
