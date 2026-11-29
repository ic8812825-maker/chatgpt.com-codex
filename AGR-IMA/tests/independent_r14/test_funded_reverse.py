from reference.r14_funded_reverse import choose

def test_control():
    z=choose(50,37,7674,300,200,26)
    assert (z["x"],z["y"],z["h"],z["net"],z["gross"],z["end"])==(14,22,48,27,99,15942)
    assert z["need"]==0

def test_no_room():
    assert choose(50,37,7674,300,200,0,cap=87)["end"]==15982
