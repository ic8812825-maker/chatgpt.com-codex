from fractions import Fraction as F
from reference.r14_adaptive_multistage import solve

S=((80,50,5),(160,50,5),(240,50,5))
def test_unconditional():
    z=solve(F(1,100),F(11,100),S,6)
    assert z["value"]==-F(304,100)
    assert z["first"]==0

def test_conditional():
    z=solve(F(1,100),F(11,100),S,6,2)
    assert z["value"]>=F(526,100)
    assert 0<=z["first"]<=F(1,10)

def test_infeasible():
    assert solve(F(1,100),F(11,100),S,3) is None

def test_resource():
    try:
        solve(F(1,100),F(11,100),S,6,2,work=1)
    except RuntimeError as e:
        assert str(e)=="INCOMPLETE_RESOURCE_BOUND"
    else:
        raise AssertionError("expected resource stop")
