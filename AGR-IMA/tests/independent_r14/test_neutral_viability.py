from reference.r14_neutral_viability import actions,outcomes,adverse_rank

def test_outcomes():
    rows=list(outcomes(4500,6600,100,50))
    assert len(rows)==101
    assert rows[0]==(5200,5900,800)
    assert rows[-1]==(-300,11400,100)

def test_rank_small():
    assert adverse_rank(0,28,0,100,150,28)==(2,(28,0,28))

def test_hold_not_active():
    assert actions(4500,0,0,100,150,6000)==()
