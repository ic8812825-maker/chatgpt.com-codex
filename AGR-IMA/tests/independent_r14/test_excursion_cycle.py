from fractions import Fraction as F
import pytest
from reference.r14_excursion_cycle import certify

def test_excursion():
    x=certify(F(1,5),300,250,c=2)
    assert (x.gain,x.worst_own_be,x.peak_drawdown_bound,x.minimum_checkpoint_wealth)==(F(296,5),252,110,50)

def test_strict_boundary():
    assert certify(F(1,5),300,597,c=2).worst_own_be==599
    with pytest.raises(ValueError):
        certify(F(1,5),300,598,c=2)

def test_drawdown():
    with pytest.raises(ValueError):
        certify(F(1,5),300,250,c=2,drawdown_cap=109)
    assert certify(F(1,5),300,250,c=2,drawdown_cap=110).peak_drawdown_bound==110

def test_no_gain():
    with pytest.raises(ValueError):
        certify(1,4,0,c=2)
