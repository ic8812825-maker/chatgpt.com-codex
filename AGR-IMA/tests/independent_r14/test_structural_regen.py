from fractions import Fraction as F
from reference.r14_structural_regen import certify

def test_example():
    z=certify(1,F(4,5),F(7,100),150,20,c=2)
    assert z["gain"]==F(1327,25)
    assert z["fees"]==F(173,25)
    assert z["credit"]==F(173,50)
    assert z["repeatable"]

def test_no_reset():
    z=certify(1,F(4,5),F(7,100),150,500,c=2)
    assert not z["repeatable"]

def test_small_excursion():
    assert certify(1,F(4,5),F(7,100),10,20,c=2)["gain"]<0
