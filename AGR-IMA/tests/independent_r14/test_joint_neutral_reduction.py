from reference.r14_joint_neutral_reduction import select

def test_control():
    assert select(50,0,-100,4500,6600,100,150,6000)==(628,-2,53,4508,6392,96,5936,106)

def test_no_credit():
    assert select(50,0,-100,4500,0,100,150,6000) is None

def test_tight_cap():
    row=select(50,0,-100,4500,6600,100,100,6000)
    assert row is not None and row[1]<0

def test_fee_accounting():
    row=select(50,0,-100,4500,6600,100,150,6000)
    assert row[3]-4500==8 and 6600-row[4]==208
