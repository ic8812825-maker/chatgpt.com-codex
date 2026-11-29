from reference.r14_reset_deficit import bridge,favorable_distance

def test_before_reversal():
    legs=((50,0),(-9,100),(-33,-100))
    assert bridge(legs,-300,4668,132,-1)==(4854,-4854,4854,2,True)
    assert favorable_distance(legs,-300,4668,132,-1)==607

def test_after_reversal():
    legs=((50,0),(-9,100),(-33,-100),(-24,-300))
    assert bridge(legs,-600,-84,84,1)==(150,-150,150,2,True)
    assert favorable_distance(legs,-600,-84,84,1)==10

def test_funded():
    assert bridge(((1,0),),300,-298,0,-1)==(0,296,-294,2,True)
