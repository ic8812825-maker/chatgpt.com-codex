from reference.r14_adaptive_allocation import solve,action

def test_default():
    z=solve()
    assert z["value"]==947 and z["first"]==17
    assert action(z,2,-297,2)==0

def test_unconditional():
    z=solve(0)
    assert z["value"]==-304 and z["first"]==0

def test_two():
    assert solve(2)["value"]==11180
