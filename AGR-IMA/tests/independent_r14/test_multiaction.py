from reference.r14_multiaction import search

def test_control():
    args=(((50,0),(-10,100)),-100,3000,0,50,200)
    a=search(*args,cap=100,depth=1)
    b=search(*args,cap=100,depth=2)
    assert a[0]==b[0]=="COMPLETE"
    assert a[1][0]==11000
    assert b[1][0]==4668
    assert b[1][4]==(("CLOSE",1,1),("OPEN",-1,-33))
    assert b[1][6]==8

def test_budget():
    assert search(((1,0),),0,0,100,50,50,depth=2,budget=1)[0]=="INCOMPLETE_RESOURCE_BOUND"

def test_no_funding():
    assert search(((50,0),),-100,5000,0,50,200,cap=100)[1][4]==()
