from fractions import Fraction as F
from reference.r14_dynamic_reversal import frontier,choose

def test_zero():
    z=choose(0)
    assert z["distance"]==300 and z["net"]==F(1,100)
    assert z["loss"]==F(76,25)

def test_positive():
    rows=frontier(50)
    assert all(z["be"]<=599 for z in rows)
    assert rows[-1]["net"]==F(17,100)
    assert rows[-1]["loss"]==F(1292,25)
    assert choose(50)["loss_per_point"]<rows[-1]["loss_per_point"]
