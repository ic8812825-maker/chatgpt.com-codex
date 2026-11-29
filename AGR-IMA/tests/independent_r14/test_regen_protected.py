from fractions import Fraction as F
from reference.r14_regen_protected import evaluate

def case(a):
    return evaluate(1,F(4,5),F(7,100),150,a,20,c=2)

def test_delay():
    assert case(50)["gain"]==F(658,100)
    assert case(50)["fail_before"]==21
    assert case(50)["fail_after"]==F(34836,100)

def test_threshold():
    assert case(57)["gain"]==F(7,100)
    assert case(58)["gain"]<0

def test_no_universal_claim():
    assert case(50)["failure_safe"]
    assert case(50)["fail_after"]>case(0)["fail_after"]
