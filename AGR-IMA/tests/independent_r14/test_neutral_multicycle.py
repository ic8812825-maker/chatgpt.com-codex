from reference.r14_neutral_multicycle import search

def test_one_group():
    status,history=search(50,0,-100,4500,6600,100,150,6000,horizon=1)
    assert status=="COMPLETE_RESTRICTED"
    assert history[-1][2]==((48,3872,7028,106),((2,53),))

def test_resource_bound():
    status,history=search(50,0,-100,4500,6600,100,150,6000,horizon=2,max_edges=1)
    assert status=="RESOURCE_BOUND" and len(history)==1

def test_terminal():
    status,history=search(50,0,-100,-300,6600,100,150,6000,horizon=2)
    assert status=="COMPLETE_RESTRICTED"
    assert history[-1][2]==((50,-300,6600,100),())
