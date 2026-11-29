from reference.r14_two_wall_minimax import solve

def test_asymmetric():
    assert solve(5000,50,50,300,100)==(5620,120,10,-10,5620,2120)

def test_zero_cost():
    assert solve(5000,50,50,300,100,c=0)==(5500,0,10,-10,5500,2000)

def test_infeasible():
    assert solve(59900,100,300,300,100) is None
