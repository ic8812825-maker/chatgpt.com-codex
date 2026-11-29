from fractions import Fraction as F
import pytest
from reference.r14_wall_cycle import certify,recovery_cycles

def test_positive():
    x=certify(F(1,5),300,c=2)
    assert x.gain==F(296,5)
    assert x.bootstrap_credit==0
    assert x.drawdown==60 and x.own_be==2

def test_recovery():
    assert recovery_cycles(F(46720,100),F(296,5))==8

def test_nonpositive():
    with pytest.raises(ValueError):
        certify(1,4,c=2)

def test_ticket_and_grid():
    x=certify(F(1,100),300,c=2,ticket=1)
    assert x.gain==F(24,25) and x.own_be==102
