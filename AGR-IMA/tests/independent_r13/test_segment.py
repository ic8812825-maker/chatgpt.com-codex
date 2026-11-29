"""R13-02 exact Fraction numerical and geometric boundary probes."""
from fractions import Fraction as F

import pytest

from reference.r9_ledger import Ledger, Leg
from reference.r9_phase_certificate import Limits
from reference.r10_replay import Checkpoint
from reference.r13_segment import audit_fixed_adverse_segment, universal_pair_impossibility


L = Limits(3, 2, 600, 1000, 1000, 20)


def state(mark, cash, reference, main, hedge):
    return Checkpoint(Ledger(mark, cash, 0, reference, 1,
                            (Leg("M", main, mark), Leg("H", hedge, mark))),
                      frozenset({"M", "H"}))


def test_full_reachable_adverse_buy_and_sell():
    sell = audit_fixed_adverse_segment(state(0, 100, 110, -1, F(1, 2)), L)
    buy = audit_fixed_adverse_segment(state(300, 100, 110, 1, -F(1, 2)), L)
    for r in (sell, buy):
        assert r.status == "CONDITIONAL_FULL_ADVERSE_BE_PASS"
        assert (r.opening_be, r.worst_be, r.closing_deficit) == (20, 320, 160)
        assert r.adverse_reachable


def test_unreachable_abstract_branch_not_reported_as_real():
    result = audit_fixed_adverse_segment(state(0, 100, 110, 1, -F(1, 2)), L)
    assert result.status == "FIXED_ADVERSE_OUTCOME_UNREACHABLE"
    assert not result.adverse_reachable
    assert result.worst_be == 320


def test_46720_deficit_endpoint_pass_but_full_adverse_fails():
    u = F(46720, 100)
    r = audit_fixed_adverse_segment(
        state(0, 1000, 1000 + u, -F(13, 10), F(52, 100)), L)
    assert r.opening_be < 600
    assert r.worst_be == u / F(78, 100) + 300
    assert r.worst_be > 600
    assert r.status == "FULL_ADVERSE_BE_REJECTED"
    assert universal_pair_impossibility(u, 1) == (
        "IMPOSSIBLE_FOR_ALL_NORMATIVE_PAIRS", F(300))


def test_exact_600_excluded_and_just_below():
    at = audit_fixed_adverse_segment(state(0, 1000, 1300, -F(3, 2), F(1, 2)), L)
    below = audit_fixed_adverse_segment(
        state(0, 1000, F(129999, 100), -F(3, 2), F(1, 2)), L)
    assert at.worst_be == 600 and at.status == "FULL_ADVERSE_BE_REJECTED"
    assert below.worst_be == F(59999, 100)
    assert below.status == "CONDITIONAL_FULL_ADVERSE_BE_PASS"
    assert universal_pair_impossibility(F(29999, 100), 1)[0] == "NOT_PROVEN_IMPOSSIBLE"


def test_invalid_pair_or_off_grid_rejected():
    with pytest.raises(ValueError):
        audit_fixed_adverse_segment(state(100, 100, 110, -1, F(1, 2)), L)
    with pytest.raises(ValueError):
        audit_fixed_adverse_segment(state(0, 100, 110, -F(9, 10), F(1, 2)), L)
    with pytest.raises(ValueError):
        universal_pair_impossibility(0, 1, be_limit=300)
