from fractions import Fraction as F
from reference.r14_matched_reserve import Leg,optimize

def test_five_legs():
    legs=(Leg("B1",F(3,10),0),Leg("B2",F(4,10),80),
          Leg("B3",F(3,10),160),Leg("S1",-F(2,10),200),
          Leg("S2",-F(3,10),100))
    m=optimize(legs,cost_per_lot=2)
    assert sum(x.lots for x in m)==F(1,2)
    assert sum(x.reserve for x in m)==52
    assert m==optimize(tuple(reversed(legs)),cost_per_lot=2)

def test_no_positive_geometry():
    assert optimize((Leg("b",1,100),Leg("s",-1,100)))==()

def test_cost_threshold():
    assert optimize((Leg("b",1,0),Leg("s",-1,4)),cost_per_lot=2)==()

def test_small_exhaustive_oracle():
    legs=(Leg("b1",F(2,100),0),Leg("b2",F(2,100),5),
          Leg("s1",-F(2,100),9),Leg("s2",-F(2,100),3))
    from itertools import product
    values=[]
    for a,b,c,d in product(range(3),repeat=4):
        if a+b==c+d:
            values.append(F(9*c+3*d-5*b-2*(a+b),100))
    assert sum(m.reserve for m in optimize(legs,cost_per_lot=1))==max(values)
