from reference.r14_funded_hysteresis import choose

def test_hedge():
    z=choose(5000,50,100,100,3000,200)
    assert z["close"]==0 and z["hedge"]==37 and z["net"]==13
    assert z["need"]==74 and z["extra"]==2674

def test_no_credit():
    assert choose(5000,50,100,0,3000,200) is None

def test_gross():
    assert choose(5000,50,100,100,3000,200,cap=50) is None
