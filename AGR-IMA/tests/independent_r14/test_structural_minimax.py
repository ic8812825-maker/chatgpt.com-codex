from reference.r14_structural_minimax import frontier,lower_bound,weighted_deficit

def test_active():
    assert frontier(0,1,300,150)[0]==(300,0,1,1,-300,300)

def test_flat():
    assert frontier(0,1,300,150,active=False)[0]==(2,2,0,0,2,2)

def test_weighted():
    assert weighted_deficit(5000,-10,50,300,120)==5120

def test_bound():
    assert lower_bound(6,300)==1800
    assert lower_bound(1000,300)==300000

def test_deficit_guard():
    assert frontier(46720,1,300,100)==()
