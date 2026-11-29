from reference.r14_multistage_reset import choose

def test_nominal():
    assert choose(3328,6,10)==(416,22652,(8,34,146,149,149),16)

def test_wide_stop():
    assert choose(3328,6,50)==(552,4896,(4,8,14,26,48),8)

def test_insufficient():
    assert choose(303,1,10) is None
