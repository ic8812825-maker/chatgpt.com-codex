from reference.r14_partial_risk import reduction,reversal

def test_full_segment():
    assert reduction(300)==()

def test_reversal():
    assert reversal(150)==(51625,20630,68,47,58,150,34225)
    assert reversal(200)==(51625,13130,43,72,58,200,34225)
    assert reversal(300)==(51625,230,0,115,58,286,34225)
    assert reversal(500)==reversal(300)
