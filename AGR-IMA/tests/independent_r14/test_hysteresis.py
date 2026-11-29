from reference.r14_hysteresis import hold_band,choose

def test_anchor():
    assert hold_band(5000,50,100,budget=60000)["adverse"]==400

def test_budget():
    z=choose(5000,50,-100,100,3000)
    assert z["adverse"]==200 and z["net"]==14 and z["fee"]==72

def test_unsafe():
    assert hold_band(600,1,0,budget=1000) is None
