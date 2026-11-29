from reference.r14_multileg_frontier import frontier

def test_hold():
    assert frontier(((1,0),),0,0,0,300,300)[0][:5]==(300,0,1,0,"HOLD")

def test_funded_reduction():
    rows=frontier(((50,0),),-100,5000,100,50,200,cap=100)
    assert rows[0][4]=="OPEN"
    assert rows[0][7]>0

def test_five_legs():
    rows=frontier(((10,0),(10,0),(10,0),(-10,0),(-10,0)),0,0,100,50,50)
    assert all(x[4]!="OPEN" for x in rows)

def test_reverse():
    rows=frontier(((10,0),),0,0,100,50,50,reverse=True)
    assert rows and all(x[7]<0 for x in rows)
