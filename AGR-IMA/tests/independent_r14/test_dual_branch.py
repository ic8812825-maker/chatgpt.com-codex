from reference.r14_dual_branch import adverse,dual

def test_boundary():
    assert [h for h,r,a in dual() if a is not None]==list(range(25,31))
    assert adverse(31) is None

def test_control():
    a=adverse(25)
    assert a[0]==20120
    assert a[-1]==34

def test_reserve_tradeoff():
    assert max(r for h,r,a in dual() if a is not None)==1626
