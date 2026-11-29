from fractions import Fraction as F
from reference.r14_preparation import candidates, best_for_reserve, frontier_at

def test_domain_and_invariant():
    rows=tuple(candidates())
    assert len(rows)==15300
    assert all(c.boundary_deficit==150+c.reserve*(300-c.distance)/c.distance for c in rows)
    assert all(c.boundary_be<=300 for c in rows)

def test_reserve_at_boundary():
    c=best_for_reserve(50)
    assert c.distance==300 and c.closed_buy==F(33,100)
    assert c.reserve==51 and c.boundary_deficit==150

def test_no_reserve_and_infeasible():
    assert best_for_reserve(0).boundary_deficit==150
    assert best_for_reserve(151) is None
    assert len(frontier_at(100))==51
