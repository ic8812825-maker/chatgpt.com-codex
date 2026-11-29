from reference.r14_neutral_multileg import frontier

def test_control():
    a=frontier(((50,0),(-50,-100)),-100,5100,6000)
    assert a[1]==(5436,36,82,(0,18),18,10536)
    assert a[-1]==(5436,1836,82,(18,0),-18,10536)

def test_no_credit():
    assert frontier(((50,0),(-50,-100)),-100,5100,0)=={}

def test_neutral_deficit():
    assert frontier(((1,0),(-1,-100)),-100,5100,6000)=={}
