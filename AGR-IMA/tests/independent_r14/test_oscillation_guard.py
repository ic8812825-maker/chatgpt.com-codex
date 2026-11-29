from reference.r14_oscillation_guard import audit,cycle

def test_hold():
    z=audit(40,20,10,500)
    assert z["hold_safe"] and z["hold_end"]==40
    assert z["hold_worst"]==240 and z["reversal_end"]==280040

def test_cycle():
    assert cycle(20,-20,10)["gain"]==-560
    assert cycle(-20,20,10)["gain"]==240
    assert cycle(20,20,10)["gain"]==0

def test_unsafe():
    assert not audit(590,1,10,1)["hold_safe"]
