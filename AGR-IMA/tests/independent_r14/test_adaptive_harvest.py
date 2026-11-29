from fractions import Fraction as F
from reference.r14_adaptive_harvest import choose

def test_shrinks():
    q=F(1,10)
    lots=[choose(q,F(76,5)+7*j,150,100,F(3,5),50,10,c=2).lot for j in range(5)]
    assert lots==[F(1,2)]*4+[F(12,100)]

def test_credit():
    assert choose(F(1,10),F(76,5),150,3,F(3,5),50,10,c=2).lot==F(1,5)

def test_hold():
    assert choose(F(1,10),F(76,5),150,F(1,5),F(3,5),50,10,c=2).lot==0

def test_unsafe():
    assert choose(F(1,10),60,150,100,F(3,5),50,10,c=2) is None
