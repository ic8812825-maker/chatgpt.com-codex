from reference.r14_harvest_branch import optimum,replay,adverse_bound,continuation

def test_optimum():
    assert optimum()==(3,1560,260,((12,13779,3321),(21,8403,8697),(34,-301,17401)))

def test_obstruction():
    assert adverse_bound(210)==(24201,40,True)

def test_continuation():
    assert continuation(16851,12,260)==6855
