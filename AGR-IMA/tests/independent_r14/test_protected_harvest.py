from fractions import Fraction as F
from reference.r14_protected_harvest import certify

def test_example():
    z=certify(F(1,10),F(1,2),50,10,150,3,2,c=2)
    assert z["gain"]==23 and z["failure"]==7
    assert z["drift"]==F(123,5)
    assert z["worst_be_bound"]==442 and z["active_safe"]
    assert z["sufficient_credit"]==F(227,5)

def test_five_failures():
    assert not certify(F(1,10),F(1,2),50,10,150,4,5,c=2)["active_safe"]

def test_monotone():
    assert certify(F(1,10),F(1,2),50,10,150,0,1,c=2)["drift"]==-F(187,5)
