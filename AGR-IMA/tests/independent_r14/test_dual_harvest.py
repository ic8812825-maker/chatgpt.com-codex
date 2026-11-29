from reference.r14_dual_harvest import choose,frontier

def test_control():
    assert choose(7842,27,99,150,300,300,100)==(9528,86,43,0,43,-16,3128,9528)

def test_dominance():
    rows=frontier(7842,27,99,150,300,300,100)
    for row in rows:
        s,b=row[3:5]
        if min(s,b):
            assert any(a[3]==s-min(s,b) and a[4]==b-min(s,b) and a[0]<=row[0] for a in rows)

def test_no_credit():
    assert choose(7842,27,99,150,0,300,100)==(15942,0,0,0,0,27,15942,5142)
