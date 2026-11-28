from dataclasses import replace
from fractions import Fraction as F
import pytest
from reference.r10_replay import Event
from reference.r12_genesis import Genesis, Journal
from reference.r12_execution import Fill, Manifest, Binding, reconcile, verify_reconciled

def fixture():
    root=Genesis("e",100,100,110,1)
    events=(Event(1,"o","OPEN",0,"B",1,90,0),
            Event(2,"a","CLOSE",0,"B",F(1,4),100,1),
            Event(3,"b","CLOSE",0,"B",F(1,4),100,1))
    journal=Journal("e",events)
    fills=tuple(Fill(k,e.kind,e.leg,e.amount,e.price,e.fee)
                for k,e in zip(("f0","f1","f2"),events))
    return root,journal,Manifest("e",fills),tuple(Binding(e.id,f.key) for e,f in zip(events,fills))

def test_distinct_equal_fills():
    args=fixture()
    s=reconcile(*args,max_events=3)
    assert (s.ledger.cash,s.ledger.net,s.ledger.wealth,s.ledger.fees,s.ledger.turnover)==(103,F(1,2),108,2,F(3,2))
    assert verify_reconciled(*args,s,max_events=3)==s

def test_duplicate_physical_fill():
    root,j,m,b=fixture()
    with pytest.raises(ValueError):
        reconcile(root,j,replace(m,fills=m.fills[:2]),b[:2]+(Binding("b","f1"),),max_events=3)

def test_omitted_fill_and_payload():
    root,j,m,b=fixture()
    with pytest.raises(ValueError):
        reconcile(root,replace(j,events=j.events[:2]),m,b[:2],max_events=3)
    with pytest.raises(ValueError):
        reconcile(root,j,replace(m,fills=m.fills[:2]+(replace(m.fills[2],fee=2),)),b,max_events=3)

def test_order_epoch_and_bound():
    root,j,m,b=fixture()
    for bad in (replace(m,epoch="other"),replace(m,fills=(m.fills[0],m.fills[2],m.fills[1]))):
        with pytest.raises(ValueError):
            reconcile(root,j,bad,b,max_events=3)
    with pytest.raises(ValueError):
        reconcile(root,j,m,b,max_events=2)

def test_forged_checkpoint():
    args=fixture()
    s=reconcile(*args,max_events=3)
    with pytest.raises(ValueError):
        verify_reconciled(*args,replace(s,ledger=replace(s.ledger,cash=1000)),max_events=3)

def test_duplicate_manifest_key():
    _,_,m,_=fixture()
    with pytest.raises(ValueError):
        replace(m,fills=m.fills+(m.fills[-1],))
