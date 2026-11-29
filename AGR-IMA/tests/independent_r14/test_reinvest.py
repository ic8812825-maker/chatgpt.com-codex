from reference.r14_reinvest import choose,replay

def test_control():
    rows=replay(7842,27,99,150,104)
    assert tuple(x[0] for x in rows)==(1,1,2,4,8,15,22,26,26)
    assert rows[-1]==(26,-2238,10184)

def test_no_credit():
    assert choose(7842,27,99,150,103)==0

def test_no_room():
    assert choose(7842,27,99,99,10000)==0
