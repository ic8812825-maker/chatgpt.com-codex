from reference.r14_joint_reserve import solve

def test_control():
    assert solve(7842,27,99,150,100,100)==((104,13346,-96,0,0,1,-1),(104,13346,96,1,28),(104,7746,96,-1,26))

def test_no_room():
    assert solve(7842,27,99,99,100,100) is None

def test_cost_exceeds_return():
    assert solve(7842,27,99,150,100,100,c=25) is None
