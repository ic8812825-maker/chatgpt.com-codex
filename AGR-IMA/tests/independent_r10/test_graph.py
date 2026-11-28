from reference.r10_graph import audit_levels, policy_frontier, freeze_graph, Edge
import pytest

@pytest.mark.parametrize("outcomes", [(), [], iter(())])
def test_empty(outcomes):
    r=audit_levels(("s",),(),{"s":{"a":outcomes}},1)
    assert r["SAFE_FOR_N"] == r["FOR_ALL_OUTCOMES"] == set()
    assert r["NO_VALID_ACTION"] == {"s"}

def test_repeated_levels():
    e=Edge("s",1,2,3,4)
    expected=("EXACT_FINITE_GRID",((1,2,4,6,4),))
    assert policy_frontier(("s",),(),{"s":{"a":iter((e,))}},"s",2)==expected

def test_frozen_reuse():
    g=freeze_graph({"s":{"a":iter(("t",))}})
    for _ in range(2):
        assert audit_levels(("s","t"),("t",),g,1)["FOR_ALL_OUTCOMES"]=={"s","t"}

def test_shared_iterator_rejected():
    it=iter(("s",))
    with pytest.raises(ValueError):
        freeze_graph({"s":{"a":it,"b":it}})

def test_unknown_successor_not_safe():
    r=audit_levels(("s","t"),("t",),{"s":{"a":iter(("t","unknown"))}},1)
    assert r["FOR_ALL_OUTCOMES"]=={"t"}
    assert r["NO_VALID_ACTION"]=={"s"}
