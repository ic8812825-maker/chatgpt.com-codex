from reference.r14_funded_sequential import solve

def test_zero_credit():
    assert solve(7842,27,99,150,0,100,100)[0]==13242

def test_three_dollars():
    assert solve(7842,27,99,150,300,100,100)==(12658,2,-2,(12658,216,2,-2,23),(8058,216,2,2,27))

def test_large_credit():
    assert solve(7842,27,99,150,2556,100,100)[0]==11398
