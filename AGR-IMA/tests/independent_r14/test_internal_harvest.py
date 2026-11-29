from fractions import Fraction as F
from reference.r14_internal_harvest import certificate,minimum_excursions

def test_positive():
    assert certificate(F(1,10),F(1,2),50,2,c=2)==(23,F(152,5),F(78,5))

def test_threshold():
    assert minimum_excursions(F(1,10),F(1,2),50,c=2)==2

def test_no_gain():
    assert minimum_excursions(F(1,10),F(1,2),4,c=2) is None

def test_monotone():
    assert certificate(F(1,10),F(1,2),50,0,c=2)[2]==-F(152,5)
