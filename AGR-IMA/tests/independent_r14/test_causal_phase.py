import pytest
from reference.r14_causal_phase import Node, Action, certify, refusal_graph

def test_unbounded_refusal_never_guarantees_reversal():
    levels,_=certify(*refusal_graph(None),100)
    assert all("pending" not in level for level in levels)

def test_bounded_refusal():
    levels,policy=certify(*refusal_graph(3),4)
    assert "3" not in levels[3] and "3" in levels[4]
    assert (4,"3","request") in policy

def test_unsafe_partial_cannot_be_pruned():
    nodes=(Node("start",True,False),Node("zero_net",False,False),Node("done",True,True))
    levels,_=certify(nodes,(Action("start","reverse",("zero_net","done")),),5)
    assert "start" not in levels[-1]

def test_empty_outcome_rejected():
    with pytest.raises(ValueError):
        certify((Node("s",True,False),),(Action("s","fake",()),),1)
