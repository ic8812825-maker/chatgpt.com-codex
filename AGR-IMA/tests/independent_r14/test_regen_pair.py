from fractions import Fraction as F
from reference.r14_regen_pair import evaluate

def test_old_lots():
    z=evaluate(1,F(4,5),F(7,100),150,20,c=2)
    assert z["gain"]==-F(8642,100)
    assert z["failure_loss"]==21

def test_small_net():
    z=evaluate(F(9,100),F(8,100),F(7,100),150,0,c=2)
    assert z["gain"]==F(28,5)
    assert z["repeatable"]

def test_deficit_blocks_small_net():
    z=evaluate(F(9,100),F(8,100),F(7,100),150,20,c=2)
    assert not z["success_safe"]
