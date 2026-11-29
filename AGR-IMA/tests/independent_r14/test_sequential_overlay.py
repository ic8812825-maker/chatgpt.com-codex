from reference.r14_sequential_overlay import solve

def test_control():
    assert solve(7842,27,99,150,300,100,100)==(11398,11,-11,16,(11398,3,3,19,11370),(7598,3,-3,13,7570))

def test_hold_only():
    assert solve(7842,27,99,99,0,100,100)[0]==13242
