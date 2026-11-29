from fractions import Fraction as F
import pytest
from reference.r9_ledger import Ledger
from reference.r14_money import Basket
from reference.r14_funding import Credit, Close, audit_batch, recovery_step

def state():
    return Basket(Ledger(0,1000,0,1000,1,()),1000).restart("M",1,0,0,0).open("H",-F(1,2),0,0,0).mark(-300,0)

def test_funded_is_not_recovered():
    r=audit_batch(state(),Credit(),(Close("H",F(1,2)),Close("M",F(1,2))),mode="CURRENT",distance=0)
    assert r.accepted and r.profit==r.loss==150
    assert r.credit==Credit() and r.wealth_change==0
    assert r.basket.aggregate_deficit==150

def test_fee_requires_funding():
    orders=(Close("H",F(1,2)),Close("M",F(1,2),1))
    r=audit_batch(state(),Credit(prior=1),orders,mode="CURRENT",distance=0)
    assert not r.accepted and r.uncovered==1
    r=audit_batch(state(),Credit(prior=1),orders,mode="PRIOR",distance=0)
    assert r.accepted and r.credit.prior==0 and r.wealth_change==-1

def test_strict_be_and_no_duplicate():
    r=audit_batch(state(),Credit(),(Close("H",F(1,2)),Close("M",F(1,2))),mode="CURRENT",distance=300)
    assert not r.accepted
    with pytest.raises(ValueError):
        audit_batch(state(),Credit(),(Close("M",F(1,2)),Close("M",F(1,2))),mode="CURRENT",distance=0)

def test_recovery_requires_actual_gain():
    assert recovery_step(F(1,2),150,distance=300,fees=0)==(150,0)
    assert recovery_step(F(1,2),150,distance=0,fees=1)==(-1,151)
