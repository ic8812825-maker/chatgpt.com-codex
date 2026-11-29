from fractions import Fraction as F
from reference.r14_dynamic_protection import optimum,frontier

def test_zero_cost():
    x=optimum(50,1,300)
    assert x.net==F(17,100) and x.deficit==101

def test_cost():
    x=optimum(50,1,300,c=2)
    assert x.net==F(18,100) and x.deficit==F(2641,25)

def test_impossible():
    assert optimum(F(2336,5),1,300) is None

def test_no_trade():
    assert optimum(0,1,300,c=400).net==1

def test_strict():
    assert not frontier(300,1,300)
