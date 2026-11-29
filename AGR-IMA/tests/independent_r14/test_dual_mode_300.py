from reference.r14_dual_mode_300 import adverse,reset_rank,actions

def test_retained():
    assert adverse(4500,6600,100,100,150,6000)==("NO_ACTIVE_ACTION",((16,9364,1736,4964),))

def test_reset():
    assert reset_rank(6600,100,6000)==19

def test_zero_cost():
    assert actions(4500,6600,100,100,150,6000,c=0)[0]==16

def test_peak():
    assert actions(0,1000,0,100,150,500)==()
