from reference.r14_dynamic_second_reversal import replay

def test_nominal():
    rows=replay()
    assert rows[0]==(0,34225,-25,58,286)
    assert rows[-1]==(300,56739,-99,95,323)
    assert all(u<600*n for _,u,_,n,_ in rows)

def test_zero():
    assert replay(0)[-1][1]==56266
