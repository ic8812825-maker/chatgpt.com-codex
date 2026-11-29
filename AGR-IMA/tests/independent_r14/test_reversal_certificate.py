from reference.r14_reversal_certificate import direct,crossing_lower_bound

def test_retained():
    assert direct(((50,0),(-9,100),(-33,-100)),-300,4668,132,cap=100)==()

def test_extra_gross():
    p=direct(((50,0),(-9,100),(-33,-100)),-300,4668,132,cap=150)[0]
    assert p==(9516,116,48,("OPEN",-1,-24),-16,84)

def test_crossing():
    assert crossing_lower_bound(4668)==8
