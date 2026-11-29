from fractions import Fraction as F
import pytest
from reference.r14_turnover_bound import reversal_turnover,adverse_bound,uniform_bound

def test_reversal():
    assert reversal_turnover(F(17,100),F(-20,100))==F(37,100)

def test_uniform():
    assert uniform_bound(10000,300,c=2)==30400
    assert uniform_bound(197,300,c=2)==F(14972,25)
    assert uniform_bound(198,300,c=2)>600

def test_variable():
    assert adverse_bound((F(1,100),F(-2,100),F(1,100)),(300,300),c=2)==F(228,25)

def test_invalid():
    with pytest.raises(ValueError):
        reversal_turnover(1,1)
