from fractions import Fraction as F
from reference.r14_journal import Terms, Event
from reference.r14_integrated_phase import Limits, analyze

def test_positive_deficit_crossing_fails():
    history=(Event("a","open",1,"M"),Event("b","open",-F(1,2),"H"),
             Event("c","mark",-100),Event("d","close",F(1,2),"H"),
             Event("e","close",F(1,2),"M"))
    ok,nodes,actions,_=analyze(Terms(1000,1,1,"F1"),0,history,
        (Event("request","open",-F(67,100),"N"),),(0,),Limits(2,1,600,F(17,100),1,0))
    assert not ok and "FAIL" in actions[0].outcomes
    assert any(n.reversed and n.safe for n in nodes)

def test_zero_deficit_one_unit_reversal_requires_two_rounds():
    history=(Event("a","open",F(1,100),"M"),)
    ok,*_=analyze(Terms(1000,1,1,"F1"),0,history,
        (Event("request","open",-F(2,100),"N"),),(0,),Limits(1,1,600,F(1,100),2,0))
    assert ok

def test_adverse_price_outcome_is_not_discarded():
    history=(Event("a","open",F(1,100),"M"),)
    ok,*_=analyze(Terms(1000,1,1,"F1"),0,history,
        (Event("request","open",-F(2,100),"N"),),(0,-600),Limits(1,1,600,F(1,100),1,0))
    assert not ok
