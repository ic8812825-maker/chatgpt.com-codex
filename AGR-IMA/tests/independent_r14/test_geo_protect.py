from fractions import Fraction as F
import pytest
from reference.r14_geo_protect import certify

def test_six():
    x=certify(1,F(99,100),100,10,6,c=2)
    assert x.gain==F(4547,50)
    assert x.loss==14
    assert x.own_be==12
    assert x.bootstrap==F(4399,50)
    assert x.block_gain==F(347,50)

def test_seven():
    with pytest.raises(ValueError):
        certify(1,F(99,100),100,10,7,c=2)

def test_zero_cost():
    x=certify(1,F(99,100),100,10,9)
    assert x.block_gain==F(89,10)
