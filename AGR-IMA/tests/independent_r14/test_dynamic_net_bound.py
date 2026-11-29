from fractions import Fraction as F
import pytest
from reference.r14_dynamic_net_bound import relaxed,eventwise_loss

def test_first_step():
    assert relaxed(50,1)==(F(5009,100),(F(9,100),))

def test_zero():
    assert relaxed(0,300)[0]==3

def test_cap():
    with pytest.raises(ValueError):
        relaxed(50,1,net_cap=F(8,100))

def test_eventwise():
    assert eventwise_loss((F(1,10),F(1,100),F(-1,100)),(-100,-200),c=2)==F(611,50)

def test_adverse_only():
    with pytest.raises(ValueError):
        eventwise_loss((1,1),(1,))
