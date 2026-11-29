from reference.r14_delayed_defense import frontier,best_joint

def test_control():
    assert frontier(2,150)==()
    assert frontier(2,300)[0]==(30295,118,16,51,217,109,51,267,232,15)
    assert best_joint(2,300)==frontier(2,300)[0]
    assert best_joint(0,300)==(30263,118,16,51,249,109,51,267,0,0)
    assert best_joint(4,300)==(30327,118,16,51,185,110,52,268,468,283)
