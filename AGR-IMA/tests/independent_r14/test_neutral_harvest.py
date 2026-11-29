from reference.r14_neutral_harvest import frontier,group,minimum_target

def test_control():
    row=frontier(5100,6000,100,150)[0]
    assert row==(600,50,4800,700,5550)
    assert group(5100,6000,row,6)==(4500,6600)

def test_threshold():
    assert minimum_target(10,2,6)==89
    assert frontier(5100,6000,100,150,a=88)==()

def test_be_and_credit():
    assert frontier(5100,6000,100,108)==()
    assert frontier(5100,0,100,150)==()

def test_peak():
    assert frontier(5100,6000,100,150,peak=2000)[0]==(216,18,1728,252,1998)
