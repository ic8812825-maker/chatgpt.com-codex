from fractions import Fraction as F
from reference.r14_asymmetric_excursion import audit,adverse_bound

def test_excursion():
    z=audit(F(1,10),F(1,5),250)
    assert z["worst_be"]==260
    assert z["gain"]==F(296,5)
    assert z["peak_drawdown_bound"]==F(277,5)
    assert z["positive_regeneration"]

def test_boundary():
    assert audit(F(1,10),F(1,5),589)["excursion_safe"]
    assert not audit(F(1,10),F(1,5),590)["excursion_safe"]

def test_adverse():
    assert adverse_bound(197,F(1,100))==F(14972,25)
    assert adverse_bound(198,F(1,100))>600
