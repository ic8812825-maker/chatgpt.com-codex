from reference.r14_multistage_retained import frontier,replay

def test_control():
    u,x,row=frontier()
    assert (u,x)==(16637,17)
    assert row[:4]==(16637,1463,28,122)
    assert [s[0] for s in row[4]]==[14,47,79,108,137,164,190,215,239,262,284]

def test_initial_be():
    assert replay(18) is None
