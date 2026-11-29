from reference.r14_global_distance import solve

def test_one():
    assert solve(0,1,1,1)==(300,304,((1,300,304),))

def test_two():
    assert solve(0,1,1,2)==(591,599,((1,291,295),(1,300,599))) or solve(0,1,1,2)==(591,599,((1,300,304),(1,291,599)))

def test_zero():
    assert solve(50,1,1,0)==(0,50,())
