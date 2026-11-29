from fractions import Fraction as F
from reference.r14_geometry_creation import overlay,threshold

def test_favorable():
    r=overlay((0,50,100,-300),F(1,5),100,cost=2)
    assert r[-1].reserve==F(92,5)
    assert r[-1].relative_wealth==F(92,5)
    assert r[-1].extra_net==0

def test_adverse():
    r=overlay((0,-100,-300),F(1,5),100,cost=2)
    assert r[-1].relative_wealth==F(-302,5)
    assert r[-1].reserve==0

def test_causal_prefix():
    a=overlay((0,50,100),F(1,5),100)
    b=overlay((0,50,-300),F(1,5),100)
    assert a[:2]==b[:2]

def test_threshold():
    assert not threshold(8,1,2)
    assert threshold(9,1,2)
