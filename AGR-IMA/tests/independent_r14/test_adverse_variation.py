from fractions import Fraction as F
from reference.r14_adverse_variation import loss_bound,max_steps,next_adverse

def test_budget():
    assert max_steps(600,300)==200
    assert max_steps(600,1)==60000
    assert max_steps(600,1,min_cost=F(1,10))==5454

def test_variable_distances():
    assert loss_bound((300,100,1))==F(401,100)

def test_wall():
    assert next_adverse(0,1,0,300,1) is None
    assert next_adverse(0,-1,0,300,1)==1
    assert next_adverse(300,1,0,300,1)==299

def test_alternating_adverse():
    p=150
    for i in range(100):
        p=next_adverse(p,1 if i%2==0 else -1,0,300,1)
    assert p==150
