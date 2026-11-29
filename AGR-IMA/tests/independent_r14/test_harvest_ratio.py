from fractions import Fraction as F
from reference.r14_harvest_ratio import optimize

def test_one():
    z=optimize(1)
    assert (z["q"],z["h"],z["k"])==(F(1,100),F(59,100),28)
    assert z["good"]==F(17042,100) and z["bad"]==-F(599,100)

def test_ten():
    z=optimize(10)
    assert (z["q"],z["h"],z["k"])==(F(2,100),F(42,100),9)
    assert z["good"]==F(11373,100)
