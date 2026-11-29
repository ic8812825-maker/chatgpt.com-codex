from reference.r14_corridor_relocation import choose

def test_positive():
    z=choose(10,20,60000,20)
    assert z["q"]==20 and z["gain"]==5920 and z["loss"]==280
    assert z["drift"]==320 and z["bootstrap"]==5820

def test_negative():
    assert choose(10,22,60000,20) is None

def test_be():
    assert choose(300,0,60000,1,t=300) is None
