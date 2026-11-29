from fractions import Fraction as F
from reference.r14_neutral_funding import exits

def test_profitable_close():
    x=next(exits(1,150,100,0,50,300,direction=1))
    assert (x.net,x.gross,x.credit,x.deficit,x.worst_deficit)==(F(17,100),F(183,100),17,50,101)

def test_loss_requires_credit():
    assert not tuple(exits(1,150,100,0,50,300,direction=-1))
    x=next(exits(1,150,100,0,50,300,direction=-1,credit=30))
    assert x.net==F(-17,100) and x.credit==F(9,2)

def test_cap_and_cost():
    assert not tuple(exits(1,150,100,0,50,300,direction=1,net_cap=F(16,100)))
    x=next(exits(1,150,100,0,50,300,direction=1,cost_per_lot=4))
    assert x.net==F(17,100) and x.deficit==F(1267,25)

def test_symmetric():
    a=tuple(exits(1,150,100,0,50,300,direction=1))
    b=tuple(exits(1,-100,-150,0,50,300,direction=-1))
    assert [(x.net,x.credit) for x in a]==[(-x.net,x.credit) for x in b]
