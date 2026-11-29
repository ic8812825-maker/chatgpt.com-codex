from reference.r14_reset_bridge import bridge,gap_after_close
LEGS=((36,0),(-14,-100),(-32,-300),(30,0))

def test_checkpoint():
    assert bridge(LEGS,0,5298,5848)==(297,297,5286,134,12)

def test_before_threshold():
    assert bridge(LEGS,0,5298,5848,limit=296) is None

def test_original():
    assert bridge(LEGS[:3],0,5358,5788) is None

def test_gap():
    assert gap_after_close(5808,-104)==5808
