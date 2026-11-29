from fractions import Fraction as F
from reference.r14_hybrid_budget import audit,recovery_blocks

def test_control():
    z=audit(F(1,10),F(1,2),50,10,150,3,2,46,c=2)
    assert z["drift"]==F(123,5)
    assert z["minimum_successes"]==2
    assert z["conditional_positive"]
    assert recovery_blocks(F(4672,10),z["drift"])==19

def test_insufficient_credit():
    assert not audit(F(1,10),F(1,2),50,10,150,3,2,45,c=2)["conditional_positive"]

def test_monotone():
    assert audit(F(1,10),F(1,2),50,10,150,0,1,46,c=2)["drift"]==-F(187,5)
