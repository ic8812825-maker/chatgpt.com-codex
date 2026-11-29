from reference.r14_neutral_trailing import frontier,stop_pnl,group_peak_bound

def test_single():
    row=frontier(5100,6000,100,150,(100,),peak=2000)[0]
    assert row==(600,50,4800,700,700)
    assert group_peak_bound(row,6)==5600

def test_two():
    assert frontier(5100,6000,100,150,(50,50),peak=2000)[0]==(400,50,4600,700,800)

def test_three():
    assert frontier(5100,6000,100,150,(33,33,34),peak=2000)[0]==(200,50,4400,700,800)

def test_stop():
    assert stop_pnl(50,0,10)==-700
    assert stop_pnl(50,99,10)==4250

def test_funding():
    assert frontier(5100,0,100,150,(100,))==()
