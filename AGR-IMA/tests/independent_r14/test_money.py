from fractions import Fraction as F
import pytest
from reference.r9_ledger import Ledger
from reference.r14_money import Basket, adverse_envelope

def initial():
    return Basket(Ledger(0,1000,0,1000,1,()),1000)

def test_partial_close_conserves_wealth_and_basis():
    b=initial().restart("M",1,0,0,0).open("H",-F(1,2),0,0,0).mark(-300,0)
    c=b.close("H",F(1,2),-300,0,0).close("M",F(1,2),-300,0,0)
    assert b.ledger.wealth == c.ledger.wealth == 850
    assert c.own_deficit == c.aggregate_deficit == 150

def test_reset_does_not_erase_aggregate_loss():
    b=initial().restart("M",1,0,0,0).mark(-300,0).close("M",1,-300,0,0)
    c=b.restart("N",-1,-300,2,0)
    assert c.own_deficit == 2
    assert c.aggregate_deficit == 302
    assert c.be() == 2 and c.be(aggregate=True) == 302

def test_cap_and_no_false_restart():
    b=initial().restart("a",1,0,0,0)
    with pytest.raises(ValueError):
        b.restart("b",1,0,0,0)
    for id in ("b","c","d","e"):
        b=b.open(id,F(1,100),0,0,0)
    with pytest.raises(ValueError):
        b.open("f",1,0,0,0)

def test_strict_envelope_and_zero_net():
    b=initial().restart("M",1,0,300,0)
    assert adverse_envelope(b,300)==(600,False)
    assert adverse_envelope(b,299)==(599,True)
    h=b.open("H",-1,0,0,0)
    assert adverse_envelope(h,300)==(None,False)
