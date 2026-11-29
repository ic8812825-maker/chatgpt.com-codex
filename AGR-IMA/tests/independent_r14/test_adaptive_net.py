from fractions import Fraction as F
from reference.r14_adaptive_net import solve

def test_one_step():
    assert solve(50,1,tick=300) is None

def test_small_grid():
    assert solve(0,3,cap=F(2,100))==(F(3,100),(F(1,100),)*3)

def test_cap():
    assert solve(50,1,cap=F(1,100)) is None

def test_fee():
    assert solve(0,1,cap=F(2,100),q0=F(2,100),c=2)==(F(2,100),(F(2,100),))
