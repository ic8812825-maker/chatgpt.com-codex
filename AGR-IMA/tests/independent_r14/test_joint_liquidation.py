from reference.r14_joint_liquidation import frontier

LEGS=((50,0),(-9,100),(-33,-100))

def test_control():
    assert frontier(LEGS,-300,4668,132)[0]==(9818,25,17,117,4718,82,-146,146)

def test_cap():
    assert frontier(LEGS,-300,4668,132,cap=116)==()

def test_zero_cost():
    assert frontier(LEGS,-300,4668,132,c=0)[0][1]==24

def test_no_reserve():
    assert frontier(LEGS,-300,4668,0)==()
