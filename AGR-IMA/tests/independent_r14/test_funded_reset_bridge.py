from reference.r14_funded_reset_bridge import bridge,harvest_needed

def test_control():
    x=bridge(50,0,-100,0,4500,6600,100,6000)
    assert (x["need"],x["fee"],x["u"],x["reserve"],x["dd"],x["best"])==(5200,200,4700,1400,300,(4,1,304))

def test_mark_invariance():
    for p in (-500,-100,0,500):
        assert bridge(50,0,-100,p,4500,6600,100,6000)["need"]==5200

def test_gain_threshold():
    assert harvest_needed(50,0,-100,4500,6600,100,6000,19)==4376
    assert harvest_needed(50,0,-100,4500,6600,100,6000,20) is None

def test_blocked():
    assert bridge(50,0,-100,0,4500,5199,100,6000)["status"]=="BLOCKED_FLAT"
