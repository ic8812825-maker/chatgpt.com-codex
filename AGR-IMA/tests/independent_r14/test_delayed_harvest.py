from reference.r14_delayed_harvest import replay,minimum

def test_minimum():
    assert minimum()==(5,(16,30279,233,51,109,232,1,30511,267))
    assert minimum(True)==(12,(128,30167,345,102,160,334,11,30501,318))
    assert replay(11,True)[6]<0
