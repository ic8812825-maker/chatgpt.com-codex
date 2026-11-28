from dataclasses import replace
from fractions import Fraction as F
from reference.r9_ledger import Ledger, Leg
from reference.r9_phase_certificate import Limits
from reference.r10_replay import Checkpoint, Event
from reference.r12_phase import inspect_route, inspect_routes

def fixture():
    s=Checkpoint(Ledger(100,100,0,110,1,(Leg("M",1,100),Leg("H",-F(1,2),100))),frozenset({"M","H"}))
    events=(Event(1,"a","CLOSE",0,"H",F(1,2),100),
            Event(2,"b","CLOSE",0,"M",1,100),
            Event(3,"c","MARK",0,price=100),
            Event(4,"d","OPEN",0,"N",-1,100),
            Event(5,"e","OPEN",0,"K",F(1,2),100))
    return s,events,Limits(2,1,600,10,10,3)

def check(s,e,l):
    return inspect_route(s,e,l,peak=100,margin=lambda _:True)

def test_flat_positive_deficit():
    assert check(*fixture())==frozenset()

def test_intermediate_net_and_loss():
    s,e,l=fixture()
    assert check(s,e,replace(l,net=F(1,2)))=={"RISK_LIMIT"}
    bad=e[:2]+(replace(e[2],fee=11),)+e[3:]
    assert "RISK_LIMIT" in check(s,bad,l)

def test_wrong_sequence_and_partial():
    s,e,l=fixture()
    assert check(s,(e[1],e[0])+e[2:],l)=={"INVALID_ROUTE"}
    assert check(s,(replace(e[0],amount=F(1,4)),)+e[1:],l)=={"INVALID_ROUTE"}
    assert check(s,e[:3]+(replace(e[3],amount=1),e[4]),l)=={"INVALID_ROUTE"}

def test_strict_pair_be():
    s,e,l=fixture()
    assert check(s,e,replace(l,be=20))=={"PAIR_BE_LIMIT"}

def test_order_independent_diagnostics():
    s,e,l=fixture()
    bad=e[:-1]
    def run(routes):
        return inspect_routes(s,routes,replace(l,net=F(1,2)),peak=100,margin=lambda _:None)
    assert run((e,bad))==run((bad,e))=={"INVALID_ROUTE","RISK_LIMIT","MARGIN_UNKNOWN"}
    assert run(())=={"OUTCOMES_UNKNOWN"}
