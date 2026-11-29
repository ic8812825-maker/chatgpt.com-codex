from reference.r14_hybrid_epoch import compare

def test_checkpoint():
    assert compare()==((11848,60,112,0,0,30),15580,11164,None)

def test_funded_reset():
    assert compare(reserve=11166)[3]==(6254,11166,1,302)

def test_reset_boundary():
    assert compare(reserve=11165)[3] is None
