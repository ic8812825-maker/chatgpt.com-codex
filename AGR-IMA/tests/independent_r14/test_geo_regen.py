from fractions import Fraction as F
import pytest
from reference.r14_geo_regen import certify

def test_positive():
    x=certify(1,F(99,100),100,400,c=2)
    assert x.gain==F(2201,25)
    assert x.worst_own_be==2
    assert x.reserve_needed==F(199,50)

def test_no_gain():
    with pytest.raises(ValueError):
        certify(1,F(1,2),10,300)

def test_grid():
    with pytest.raises(ValueError):
        certify(1,F(999,1000),100,100)
