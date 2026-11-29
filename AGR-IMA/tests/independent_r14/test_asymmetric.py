from fractions import Fraction as F
from reference.r14_asymmetric import choose

def test_control():
    z=choose(F(1,10),F(1,2),F(1,100),a=150,b=1)
    assert z["bad_main"]==F(4,100)
    assert z["loss"]==F(2396,100)
    assert z["good"]==F(561,10)
    assert z["drift"]==F(3214,100)

def test_small_main():
    z=choose(F(1,100),F(1,2),F(1,100),a=150,b=1)
    assert z["loss"]==F(554,100)
    assert z["good"]==F(6996,100)
    assert z["drift"]==F(6442,100)
