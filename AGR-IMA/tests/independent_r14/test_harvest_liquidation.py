from reference.r14_harvest_liquidation import plan,optimum,variable_minimum

def test_control():
    assert plan(118)==(118,1824,12,545,2832)
    assert plan(12)==(12,128,167,33,4008)
    assert optimum()==((116,1792,12,161,2784),(107,1648,13,81,2782))
    assert variable_minimum()==(12,1382,2764,1)
