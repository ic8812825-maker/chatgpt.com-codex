from reference.r14_regeneration_ladder import ladder,admissible,max_failures

def test_ladder():
    p=ladder(5)
    assert tuple(x[0] for x in p["rows"])==(1,2,4,8,16,32)
    assert p["credit"]==9488 and p["gain"]==48

def test_bridge_checkpoint():
    assert max_failures(1400,300,6000)==2

def test_cap():
    assert ladder(5,cap=31) is None

def test_zero_cost():
    assert tuple(x[0] for x in ladder(3,c=0)["rows"])==(1,2,4,8)
