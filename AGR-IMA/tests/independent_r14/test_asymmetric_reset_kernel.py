from reference.r14_asymmetric_reset_kernel import choose,group

def test_six_protected():
    assert choose(1848,6)==(1,1,0,304,296)
    assert choose(3328,6)==(1,1,50,554,15046)

def test_max_ratio():
    assert choose(11320,6)==(1,1,59,599,17701)
    assert group(11320,6,1,599,17701)==(True,14107,25427)

def test_no_funding():
    assert choose(303,1) is None
