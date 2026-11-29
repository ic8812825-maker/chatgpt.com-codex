from reference.r14_retained_harvest import choose

def test_control():
    z=choose(7842,27,99,150,300,150,100,10,6,1)
    assert z["h"]==16 and z["gain"]==1536 and z["loss"]==224
    assert z["drift"]==892 and z["worst"]==16166

def test_no_room():
    assert choose(7842,27,99,99,300,150,100,10,6,1) is None
