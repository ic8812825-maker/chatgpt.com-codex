from reference.r14_reentry_guard import choose,settle,group_peak_bound

def test_initial():
    assert choose(50,0,0,3328,800,2000)==("ENTER",8)

def test_stop_exhausts_cycle_budget():
    p=settle(0,8,-10)
    assert p==-112
    assert choose(60,50,p,3328,800,2000)==("HOLD",0)

def test_profit_reentry():
    assert choose(100,50,368,3328,800,2000)==("ENTER",34)

def test_no_repeat():
    assert choose(50,50,368,3328,0,2000)==("HOLD",0)

def test_global():
    assert choose(50,0,0,3328,1700,2000)==("UNSAFE_HOLD",0)
    assert group_peak_bound(2000,6,416)==6496
