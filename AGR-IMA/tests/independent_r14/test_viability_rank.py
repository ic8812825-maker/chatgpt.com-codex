from reference.r14_viability_rank import kernel

def test_relative():
    z=kernel(60000,100)
    assert not z["kernel"] and z["rank"]==197 and z["loss"]==304

def test_wall():
    z=kernel(60000,20,geometry="wall")
    assert z["kernel"] and z["gain"]==5920 and z["recovery"]

def test_zero_drift():
    z=kernel(100,1,d=4,c=2,geometry="wall")
    assert z["kernel"] and not z["recovery"]
