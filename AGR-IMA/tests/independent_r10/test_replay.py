from fractions import Fraction as F
import pytest
from reference.r9_ledger import Ledger, Leg
from reference.r10_replay import Checkpoint, Event, apply, replay

def start():
    return Checkpoint(Ledger(100,100,0,110,1,(Leg("B",1,90),)),frozenset({"B"}))

def test_duplicate_partial():
    s=start()
    e=Event(1,"fill1","CLOSE",0,"B",F(1,4),100,1)
    t=apply(s,e)
    assert t.ledger.cash==F(203,2)
    assert t.ledger.net==F(3,4)
    assert t.ledger.wealth==109
    assert t.ledger.turnover==F(1,4)
    assert apply(t,e) is t
    with pytest.raises(ValueError):
        apply(t,Event(1,"fill1","CLOSE",0,"B",F(1,2),100,1))

def test_closed_id_never_reused():
    s=apply(start(),Event(1,"f1","CLOSE",0,"B",1,100))
    assert not s.ledger.legs and s.used_legs=={"B"}
    with pytest.raises(ValueError):
        apply(s,Event(2,"f2","OPEN",0,"B",-1,100))
    t=apply(s,Event(2,"f2","OPEN",0,"S",-1,100))
    assert t.used_legs=={"B","S"}

def test_gap_and_invalid_close():
    s=start()
    for e in (Event(2,"f","MARK",0,price=101),
              Event(1,"f","CLOSE",0,"B",2,100)):
        with pytest.raises(ValueError):
            apply(s,e)
    assert s.ledger.cash==100 and not s.events

def test_replay_exact():
    s=start()
    a=Event(1,"m","MARK",0,price=105,fee=1)
    b=Event(2,"c","CLOSE",0,"B",1,104,1)
    states=replay(s,(a,a,b,a))
    assert len(states)==3
    assert states[1].ledger.wealth==114
    assert states[2].ledger.wealth==112
    assert states[2].ledger.cash==112
    assert states[2].ledger.fees==2
    assert states[2].ledger.turnover==1
