from reference.r14_neutral_reinvest import choose,replay

def test_control():
    assert choose(5100,6000,0,100,150,6000)==(600,50,700,4800,5600,100)
    rows=replay(5100,6000,0,100,150,6000)
    assert len(rows)==9 and rows[-1]==(50,-300,11400,100,5600)

def test_tight_peak():
    assert choose(5100,6000,0,100,150,2000)==(204,17,238,1632,1904,34)

def test_no_credit():
    assert choose(5100,0,0,100,150,6000) is None

def test_adaptive():
    rows=replay(5100,1500,0,100,150,6000,steps=3)
    assert [x[0] for x in rows]==[15,17,19]
