from dataclasses import replace
from reference.r9_ledger import Ledger, Leg
from reference.r9_phase_certificate import Limits
from reference.r10_replay import Checkpoint, Event, apply
from reference.r10_phase import Branch, certify_replay

def start():
    return Checkpoint(Ledger(100,100,0,101,1,(Leg("B",1,100),)),frozenset({"B"}))

def check(s,branches,margin=lambda _:True):
    return certify_replay(s,branches,Limits(2,2,10,2,2,2),peak=100,margin=margin)

def test_fia_d01_forged_cash():
    s=start()
    e=Event(1,"m","MARK",0,price=100)
    t=apply(s,e)
    forged=replace(t,ledger=replace(t.ledger,cash=1000))
    assert check(s,(Branch((e,),(forged,)),))=="INVALID_REPLAY"

def test_intermediate_loss_not_hidden():
    s=start()
    a=Event(1,"a","MARK",0,price=97)
    b=Event(2,"b","MARK",0,price=100)
    t=apply(s,a)
    u=apply(t,b)
    assert check(s,(Branch((a,b),(t,u)),))=="UNSAFE"
    assert check(s,(Branch((a,b),(u,)),))=="INVALID_REPLAY"

def test_no_outcome_vs_no_change():
    s=start()
    assert check(s,())=="UNKNOWN"
    assert check(s,(Branch((),()),))=="CONSISTENT_DECLARED_REPLAY"
    assert check(s,(Branch((),()),),lambda _:None)=="UNKNOWN"

def test_duplicate_and_conflict():
    s=start()
    e=Event(1,"m","MARK",0,price=101)
    t=apply(s,e)
    assert check(s,(Branch((e,e),(t,)),))=="CONSISTENT_DECLARED_REPLAY"
    bad=replace(e,price=102)
    assert check(s,(Branch((e,bad),(t,)),))=="INVALID_REPLAY"

def test_one_unsafe_branch_blocks():
    s=start()
    e=Event(1,"m","MARK",0,price=97)
    assert check(s,(Branch((),()),Branch((e,),(apply(s,e),))))=="UNSAFE"
