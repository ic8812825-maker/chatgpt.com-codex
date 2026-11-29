from reference.r14_retained_return_harvest import choose,replay

def test_control():
    rows=replay()
    assert [r[0] for r in rows]==[9,11,13,15,18,22,26,31,35]
    assert rows[-1]==(35,-431,17331)

def test_strict():
    assert choose(16849)==9
    assert 16849-98*10>=600*26
