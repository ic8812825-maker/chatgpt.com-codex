from fractions import Fraction as F
from reference.r14_regeneration import cycle

def test_favorable():
    x=cycle(F(1,5),300,cost=2)
    assert x.gain==F(288,5)
    assert x.required_credit==F(4,5)
    assert x.gross==F(2,5)

def test_adverse():
    x=cycle(F(1,5),300,cost=2,adverse=True)
    assert x.gain==F(-312,5)
    assert x.required_credit==F(312,5)

def test_zero_cost():
    assert cycle(F(1,100),300).gain==3
    assert cycle(F(1,100),300,adverse=True).gain==-3

def test_break_even():
    assert cycle(1,12,cost=2).gain==0
