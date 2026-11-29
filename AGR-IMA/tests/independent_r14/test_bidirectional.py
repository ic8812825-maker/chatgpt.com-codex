from fractions import Fraction as F
from reference.r14_bidirectional import choose,frontier

def test_hedge():
    x=choose(F(1,10),F(76,5),50,10,150,100,F(3,5),c=2)
    assert x.overlay==-F(9,100) and x.worst==-F(46,100)

def test_hold_expensive():
    assert choose(F(1,10),F(76,5),50,10,150,100,F(3,5),c=6).overlay==0

def test_neutral_excluded():
    assert all(x.overlay>-F(1,10) for x in frontier(F(1,10),F(76,5),50,10,150,100,F(3,5)))

def test_unsafe():
    assert choose(F(1,10),60,50,10,150,100,F(3,5)) is None
