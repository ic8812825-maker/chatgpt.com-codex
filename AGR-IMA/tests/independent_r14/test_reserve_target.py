from reference.r14_reserve_target import target, adverse_rank

LEGS=((50,0),(-9,100),(-33,-100))

def test_targets():
    for k,h in ((0,25),(6,31),(10,35),(20,46),(32,58)):
        assert target(LEGS,-300,4668,4668,132,k)[0][1]==h
    assert not target(LEGS,-300,4668,4668,132,50)

def test_bases():
    assert target(LEGS,-300,4668,4968,132,0)[0][1]==26

def test_rank():
    assert adverse_rank(1922,0,6000)==6
    assert adverse_rank(1922,0,500)==0
    assert adverse_rank(1922,5500,6000)==1
