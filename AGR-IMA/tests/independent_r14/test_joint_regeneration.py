from fractions import Fraction as F
from reference.r14_joint_regeneration import audit,recovery

def test_positive():
    z=audit(F(1,10),F(1,2),F(1,100),1,a=150,b=1)
    assert z["good"]==F(561,10)
    assert z["bad"]==-F(329,10)
    assert z["group_gain"]==F(232,10)
    assert z["certified"]
    assert recovery(F(4672,10),z)==21

def test_negative():
    assert not audit(F(1,10),F(1,2),F(1,100),2,a=150,b=1)["certified"]
