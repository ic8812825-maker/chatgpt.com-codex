from fractions import Fraction as F
from reference.r14_protect_optimum import optimum,boundary

def test_nominal_example():
    assert optimum(F(3,2),c=2)==(F(3,2),F(149,100),299,1,F(43354,100),F(15,2),57,57)

def test_zero():
    assert optimum(F(3,2))[-2:]==(297,296)

def test_boundary():
    assert boundary(1,F(99,100),100,6,c=2)==F(6704,601)

def test_full_move():
    assert boundary(1,F(99,100),299,1)<300
