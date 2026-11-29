from fractions import Fraction as F
from reference.r14_robust_asymmetric import optimize

def test_ten_points():
    z=optimize(F(1,100),10,F(6,10))
    assert z["h"]==F(21,100)
    assert z["x"]==289
    assert z["gain"]==F(5681,100)
    assert z["loss"]==F(598,100)
    assert z["be"]==596
    assert z["max_bad"]==9
    assert z["drift"]==F(299,100)

def test_twenty_points():
    z=optimize(F(1,100),20,F(6,10))
    assert z["h"]==F(12,100)
    assert z["gain"]==F(2996,100)
    assert z["loss"]==F(592,100)
    assert z["max_bad"]==5
