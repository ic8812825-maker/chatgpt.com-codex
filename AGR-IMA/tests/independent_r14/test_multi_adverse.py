from reference.r14_multi_adverse import first,optimistic

def test_first():
    assert first(2754,5192)==(5788,0,82,0,1,16,10,2788)

def test_bound():
    assert optimistic(5788,150,100)==((20,11788),(40,23788),(80,47788))

def test_exact_boundary():
    assert optimistic(299,1,2)==((1,599),)
