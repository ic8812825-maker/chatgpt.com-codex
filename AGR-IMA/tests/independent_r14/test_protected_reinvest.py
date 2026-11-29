from reference.r14_protected_reinvest import choose,frontier

def test_control():
    args=(2754,27,99,150,5192,15,300,200)
    assert choose(*args)==(1,24,2758,5088,97,96)
    assert len(frontier(*args))==328

def test_no_reduction():
    assert choose(2754,27,99,150,5192,0,300,200)==(0,24,2754,5192,99,200)

def test_insufficient_reserve():
    assert choose(7842,27,99,150,104,15,300,200) is None
