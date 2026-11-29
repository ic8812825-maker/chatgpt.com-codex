from fractions import Fraction as F
from reference.r14_structural_bidirectional import choose,frontier

def test_funded_reduction():
    z=choose(F(1,2),50,100,100,F(1,2),50,300)
    assert z["kind"]=="REDUCE"
    assert z["net"]==F(18,100)
    assert z["worst"]==F(10464,100)

def test_unfunded_reduction():
    z=choose(F(1,2),50,100,2,2,50,300)
    assert z["kind"]=="HEDGE"
    assert z["net"]==F(-1,10)
    assert z["worst"]==F(562,10)

def test_no_neutral():
    assert all(z["net"] for z in frontier(F(1,2),50,100,100,2,50,300))
