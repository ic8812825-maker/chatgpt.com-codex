from reference.r14_emergency_frontier import select

def test_flat():
    assert select(50,-100,0,5000,6000,2000,8000,active=False)==(100,5100,0,100,None)

def test_active():
    assert select(50,-100,0,5000,6000,2000,8000)==(504,5504,-1,102,2)

def test_no_funding():
    assert select(50,-100,0,5000,0,2000,8000) is None

def test_no_headroom():
    assert select(50,-100,0,5000,6000,8000,8000,active=False) is None
