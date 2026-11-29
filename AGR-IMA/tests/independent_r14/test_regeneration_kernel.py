from fractions import Fraction as F
from reference.r14_regeneration_kernel import choose,frontier

def test_retained():
    z=choose(F(1,2),F(3,5),400,300,F(106,5),0)
    assert z["close_buy"]==0
    assert z["close_sell"]==F(18,100)
    assert z["net"]==F(8,100)
    assert z["worst"]==F(4556,100)
    assert z["remaining_credit"]==F(5364,100)

def test_invariant():
    for z in frontier(F(1,2),F(3,5),400,300,F(106,5),0):
        assert z["deficit"]==F(106,5)+z["fee"]
        assert z["be"]<=599
        assert z["remaining_credit"]>=0
