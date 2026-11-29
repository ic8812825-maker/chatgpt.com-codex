from fractions import Fraction as F
from reference.r14_journal import Terms, Journal, Event
from reference.r14_execution_outcomes import outcomes, all_outcomes_safe

def test_m7_partial_zero_net():
    t=Terms(1000,1,1,"F1")
    j=Journal(t,0)
    for i,e in enumerate((Event("a","open",1,"M"),Event("b","open",-F(1,2),"H"),
        Event("c","mark",-100),Event("d","close",F(1,2),"H"),
        Event("e","close",F(1,2),"M"))):
        last=j.append(i,e)
    branches=outcomes(t,last.after,last.remainder,Event("f","open",-F(67,100),"N"))
    assert len(branches)==68
    assert branches[50].status=="FAIL_CONTRACT"
    assert branches[67].status=="FULL"
    assert not all_outcomes_safe(branches)

def test_flat_transition_is_not_completed_reversal():
    t=Terms(1000,1,1,"F3",100)
    j=Journal(t,0)
    j.append(0,Event("a","open",F(1,100),"M"))
    last=j.append(1,Event("b","close",F(1,100),"M"))
    branches=outcomes(t,last.after,last.remainder,Event("c","open",-F(1,100),"N"))
    assert branches[0].status=="REJECTED_UNCHANGED"
    assert branches[0].record is None
    assert branches[1].status=="FULL"
