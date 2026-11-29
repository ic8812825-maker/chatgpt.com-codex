from fractions import Fraction as F
from reference.r14_hybrid_adaptive_harvest import choose

def test_failures():
    p=F(0)
    credit=F(100)
    lots=[]
    for _ in range(6):
        z=choose(F(1,10),p,credit,F(6,10))
        lots.append(z["h"])
        p-=z["failure"]
        credit-=z["failure"]
    assert lots==[F(1,2)]*4+[F(12,100),F(0)]
    assert p==-F(2968,100)

def test_credit():
    assert choose(F(1,10),0,31,F(6,10))["h"]==F(4,100)
    assert choose(F(1,10),0,30,F(6,10)) is None

def test_profit():
    assert choose(F(1,10),23,100,F(6,10))["h"]==F(1,2)
