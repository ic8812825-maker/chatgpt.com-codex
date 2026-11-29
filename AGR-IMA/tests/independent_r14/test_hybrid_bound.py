from fractions import Fraction as F
from reference.r14_hybrid_bound import bound,reset_benchmark

def test_horizons():
    assert [bound(n,c=2) for n in (6,10,100,1000,10000)]==[F(456,25),F(152,5),304,3040,30400]

def test_budget():
    assert reset_benchmark(197,600,c=2)==(F(14972,25),302,True)
    assert not reset_benchmark(198,600,c=2)[2]

def test_ticket():
    assert reset_benchmark(1,100,c=2,t=3)==(F(226,25),602,False)
