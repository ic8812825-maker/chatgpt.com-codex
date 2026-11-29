from reference.r14_intramove_hedge import evaluate,frontier

def test_control():
    p=evaluate(1,21,100,10)
    assert p["safe"] and p["target"]==3812 and p["stopped_down"]==-598
    assert p["stop_worst"]==596 and p["net"]==-20

def test_boundary():
    assert not evaluate(1,22,100,10)["safe"]
    assert max(h for h,p in frontier(1,100,10,1400))==21

def test_funding():
    assert not frontier(1,100,10,303)

def test_no_universal_gain():
    assert all(p["stopped_down"]<0 for h,p in frontier(1,100,10,1400))
