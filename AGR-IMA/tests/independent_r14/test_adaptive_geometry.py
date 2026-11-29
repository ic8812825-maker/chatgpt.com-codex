from reference.r14_adaptive_geometry import optimize

def test_control():
    assert optimize()==(33485,((10,23,8),(23,39,13),(39,54,24),(54,70,43),(70,87,80),(87,300,149)))

def test_funding():
    assert optimize(reserve=2495) is None

def test_baseline():
    assert optimize(cap=1)[0]==296
