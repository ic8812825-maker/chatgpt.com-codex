from fractions import Fraction as F
from reference.r14_regenerative_invariant import turnover,wall

def test_turnover():
    z=turnover(100,F(1,100),1,1,c=2)
    assert z["turnover_min"]==2
    assert z["opens_min"]==F(1,2)
    assert z["cost_min"]==4

def test_wall():
    z=wall(F(1,10),F(1,5))
    assert z["gross"]==F(1,2)
    assert z["setup"]==1
    assert z["gain"]==F(148,5)
    assert z["initial_be"]==10
    assert z["safe_active"] and z["next_open_funded"]
