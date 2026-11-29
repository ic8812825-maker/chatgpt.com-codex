from reference.r14_dynamic_retained import frontier,relaxed_lower_bound

def test_control():
    assert frontier()==(17784,12,147,0,6,2,30,13194,16)

def test_bound():
    assert relaxed_lower_bound(599,1)==601
    assert relaxed_lower_bound()<17784
