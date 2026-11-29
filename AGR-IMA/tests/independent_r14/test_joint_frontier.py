from fractions import Fraction as F
from reference.r14_joint_frontier import choose,frontier

def test_minimax():
    z=choose(F(1,10),-F(78,10),100,F(6,10))
    assert z["main"]==F(1,100)
    assert z["harvest"]==0
    assert z["worst_deficit"]==-F(61,10)

def test_credit():
    assert not frontier(F(1,10),15,0,F(6,10))

def test_no_double_count():
    z=choose(F(1,10),-F(78,10),100,F(6,10))
    assert z["close"]==F(9,100)
    assert z["credit"]==F(167,10)
