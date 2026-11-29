from reference.r14_multi_ratio import optimize

def test_default():
    z=optimize()
    assert z["h"]==(18,9,6)
    assert z["gain"]==869
    assert z["all_bad"]==601
    assert z["be_numerator"]==599

def test_insufficient():
    assert optimize(credit=303) is None
