from fractions import Fraction as F
from reference.r14_structural_reverse import choose,frontier

def test_common_entry():
    assert choose(1,F(4,5),300,300,20,0) is None

def test_retained():
    z=choose(1,F(4,5),300,450,20,0)
    assert z.net==-F(7,100) and z.end_deficit==41
    assert z.credit==0

def test_no_double_count():
    for z in frontier(1,F(4,5),300,450,20,0,c=2):
        assert z.end_deficit==20+z.fees+300*abs(z.net)

def test_impossible_be():
    assert choose(1,F(4,5),300,450,500,0) is None
