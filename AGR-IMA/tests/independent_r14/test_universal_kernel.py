from reference.r14_universal_kernel import Edge,solve

def test_safe_but_no_progress():
    k,w=solve(("hold","gain"),(Edge("hold","wait",("hold","gain")),Edge("gain","stay",("gain",))),("hold","gain"),("gain",))
    assert k=={"hold","gain"} and w=={"gain"}

def test_recurrent_progress():
    k,w=solve(("a","b"),(Edge("a","go",("b",)),Edge("b","go",("a",))),("a","b"),("b",))
    assert k==w=={"a","b"}

def test_unsafe_outcome():
    k,w=solve(("a","fail"),(Edge("a","trade",("a","fail")),),("a",),("a",))
    assert not k and not w

def test_dead_end_not_infinite():
    assert solve(("a",),(),("a",),("a",))==(frozenset(),frozenset())
