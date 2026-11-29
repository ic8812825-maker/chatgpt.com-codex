from reference.r14_protected_reset import choose,group

def test_six():
    assert choose(6)==(6,1848,13660,-1702,26)

def test_cap():
    assert choose(37)==(38,11320,23324,-11174,58)
    assert choose(38) is None

def test_group():
    assert group(1848,6,7)==(True,248,2096)
    assert group(1848,6,6)==(True,-48,1800)
