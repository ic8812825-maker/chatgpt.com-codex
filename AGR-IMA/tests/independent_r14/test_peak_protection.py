from reference.r14_peak_protection import optimize

def test_ten():
    assert optimize(1000)==(6938,((10,25,8),(25,40,14),(40,300,25)))

def test_twenty():
    assert optimize(2000)==(22328,((10,28,8),(28,46,16),(46,61,32),(61,75,57),(75,300,94)))

def test_fifty():
    assert optimize(5000)[0]==33485

def test_too_small():
    assert optimize(300) is None
