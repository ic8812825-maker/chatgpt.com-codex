from reference.r14_second_reversal import minimum_credit,lower_bound

def test_control():
    assert lower_bound()==172
    assert minimum_credit(150)==(29444,97,75,115,149,34339)
    assert minimum_credit(200)==(21944,72,100,115,199,34339)
    assert minimum_credit(300)==(6944,22,150,115,299,34339)
    assert minimum_credit(500)==(344,0,172,115,343,34339)
