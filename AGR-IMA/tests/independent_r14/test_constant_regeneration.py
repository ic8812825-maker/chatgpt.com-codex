from reference.r14_constant_regeneration import group,minimum_successes,frontier

def test_six():
    p=group(6,7)
    assert (p["gain"],p["credit"],p["excursion"],p["peak"])==(248,1826,2128,2428)

def test_threshold():
    assert minimum_successes(6)==7
    assert minimum_successes(37)==39
    assert group(37,38)["gain"]==0

def test_bridge():
    assert not frontier(6,7,1400,300,6000)
    assert [h for h,p in frontier(4,5,1400,300,6000)]==[1]

def test_zero_cost():
    assert minimum_successes(6,c=0)==7
