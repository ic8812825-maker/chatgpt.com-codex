from dataclasses import replace
from fractions import Fraction as F
import pytest
from reference.r10_replay import Event
from reference.r12_genesis import Genesis, Journal, reconstruct, verify_checkpoint

def fixture():
    root=Genesis("cycle1",100,100,110,1)
    journal=Journal("cycle1",(
        Event(1,"o","OPEN",2,"B",1,100,1),
        Event(2,"m","MARK",2,price=110),
        Event(3,"c","CLOSE",0,"B",1,110,1)))
    return root,journal

def test_exact_reconstruction():
    root,journal=fixture()
    s=reconstruct(root,journal,max_events=3)
    assert (s.ledger.cash,s.ledger.wealth,s.ledger.fees,s.ledger.turnover)==(108,108,2,2)
    assert s.ledger.deficit==2 and not s.ledger.legs
    assert s.used_legs==frozenset({"B"})
    assert verify_checkpoint(root,journal,s,max_events=3)==s

def test_forged_state_rejected():
    root,journal=fixture()
    s=reconstruct(root,journal,max_events=3)
    for forged in (replace(s,ledger=replace(s.ledger,cash=1000)),
                   replace(s,ledger=replace(s.ledger,fees=0)),
                   replace(s,used_legs=frozenset())):
        with pytest.raises(ValueError):
            verify_checkpoint(root,journal,forged,max_events=3)

def test_epoch_and_bound():
    root,journal=fixture()
    with pytest.raises(ValueError):
        reconstruct(root,replace(journal,epoch="other"),max_events=3)
    with pytest.raises(ValueError):
        reconstruct(root,journal,max_events=2)

def test_duplicate_and_gap():
    root,journal=fixture()
    e=journal.events[0]
    with pytest.raises(ValueError):
        Journal(root.epoch,(e,replace(e,seq=2)))
    with pytest.raises(ValueError):
        Journal(root.epoch,(replace(e,seq=2),))

def test_empty_and_exact_types():
    root,_=fixture()
    assert reconstruct(root,Journal(root.epoch,()),max_events=0)==root.initial()
    with pytest.raises(TypeError):
        replace(root,cash=100.0)
    assert replace(root,cash=F(100,3)).initial().ledger.cash==F(100,3)
