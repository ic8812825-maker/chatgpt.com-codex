from fractions import Fraction as F
from reference.r14_retention_cycle import certify,repeated

def test_control():
    z=certify(F(1,10),F(1,2),F(1,100))
    assert z["good"]==F(61,10)
    assert z["bad"]==-F(187,5)
    assert z["good_credit"]==F(6,5)
    assert z["safe"]
    assert repeated(z,0)["positive"]
    assert not repeated(z,1)["positive"]

def test_no_reduction():
    assert certify(F(1,10),F(1,2),F(1,10))["good"]==-F(74,10)
