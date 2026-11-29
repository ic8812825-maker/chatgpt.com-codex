from fractions import Fraction as F
import pytest
from reference.r9_ledger import Ledger
from reference.r14_money import Basket
from reference.r14_geometry import Geometry

def pair(mark):
    b=Basket(Ledger(0,1000,0,1000,1,()),1000)
    return b.restart("M",1,0,0,0).mark(mark,0)

def test_due_and_early():
    b=pair(-300)
    assert Geometry(0,1,"FIXED_300").assess(b)["mandatory_reversal_due"]
    assert not Geometry(0,1,"ADAPTIVE").assess(b)["mandatory_reversal_due"]
    a=pair(-100)
    c=a.open("H",-2,-100,0,0)
    with pytest.raises(ValueError):
        Geometry(0,1,"FIXED_300").confirm_reversal(a,c)
    assert Geometry(0,1,"EARLY_OR_300").confirm_reversal(a,c).anchor==-100

def test_no_fake_reversal():
    b=pair(-300)
    with pytest.raises(ValueError):
        Geometry(0,1,"FIXED_300").confirm_reversal(b,b)
