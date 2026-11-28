"""Additional boundary checks. Audit only."""
from fractions import Fraction as F
from pathlib import Path
import subprocess
import sys

import pytest

from reference.r9_grid_route import minimum_cost_route
from reference.r9_ledger import Ledger, Leg
from reference.r10_replay import Checkpoint, Event, apply


def test_exact_fees_and_same_mark_capital_conservation():
    start = Checkpoint(Ledger(100, 100, 0, 110, 1, (Leg("B", 1, 90),)), frozenset({"B"}))
    zero = apply(start, Event(1, "a", "CLOSE", 0, "B", F(1, 4), 100))
    assert zero.ledger.equity == start.ledger.equity == 110
    fee = apply(zero, Event(2, "b", "CLOSE", 0, "B", F(3, 4), 100, F(1, 3)))
    assert fee.ledger.equity == fee.ledger.cash == F(329, 3)
    assert fee.ledger.fees == F(1, 3)


def test_reject_sequence_conflict_and_invalid_reserve():
    start = Checkpoint(Ledger(100, 100, 0, 110, 1, (Leg("B", 1, 90),)), frozenset({"B"}))
    first = apply(start, Event(1, "a", "MARK", 0, price=100))
    with pytest.raises(ValueError):
        apply(first, Event(1, "different", "MARK", 0, price=101))
    with pytest.raises(ValueError):
        apply(first, Event(1, "a", "MARK", 0, price=101))
    with pytest.raises(ValueError):
        Event(2, "b", "MARK", -1, price=100)
    with pytest.raises(ValueError):
        apply(first, Event(2, "b", "CLOSE", 1, "B", 1, 100))
    assert first.ledger.equity == 110


def test_be_strict_at_boundary():
    args = dict(gross_cap=2, max_fill=2, deficit=600, be_cap=600,
                unit_value=1, per_unit=0, ticket=0)
    assert minimum_cost_route((1, 0), (1, 0), **args) is None
    assert minimum_cost_route((2, 0), (2, 0), **args) == (0, ((2, 0),))


def test_minimum_crossing_geometry_by_exhaustive_pairs():
    # With U=467.20 and cap BE=600, 77 units fail and 78 pass.
    nodes = [(b, s) for b in range(235) for s in range(235-b)
             if F(2336, 5) < 6 * abs(b-s)]
    by_buy = {}
    by_sell = {}
    for b, s in nodes:
        by_buy.setdefault(b, []).append(s)
        by_sell.setdefault(s, []).append(b)
    edges = [(abs(after-before), fixed+max(before, after))
             for groups in (by_buy, by_sell)
             for fixed, changing in groups.items()
             for before in changing if before < fixed
             for after in changing if after > fixed]
    assert min(x[0] for x in edges) == 156
    assert min(x[1] for x in edges) == 234
    assert (156, 234) in edges


def test_declared_phase_outcomes_and_forged_event_after_import_isolation():
    # The alias exists in the child only. This isolates the economic contract
    # from the independently characterized package import error.
    root = Path(__file__).resolve().parents[2]
    code = (
        f"import sys; sys.path.insert(0, {str(root)!r})\n"
        + """from importlib import import_module
sys.modules['r9_ledger'] = import_module('reference.r9_ledger')
from reference.r9_ledger import Ledger, Leg
from reference.r10_phase import Branch, Limits, certify_replay
from reference.r10_replay import Checkpoint, Event, apply
from dataclasses import replace

root = Checkpoint(Ledger(100, 100, 0, 110, 1, (Leg('B', 1, 90),)), frozenset({'B'}))
limits = Limits(2, 2, 600, 2, 2, 2)
def check(branches):
    return certify_replay(root, branches, limits, peak=110, margin=lambda _: True)

down = Event(1, 'm1', 'MARK', 0, price=97)
up = Event(2, 'm2', 'MARK', 0, price=100)
low = apply(root, down)
end = apply(low, up)
assert check(()) == 'UNKNOWN'
assert check((Branch((), ()),)) == 'CONSISTENT_DECLARED_REPLAY'
assert check((Branch((down, up), (low, end)),)) == 'UNSAFE'
forged = replace(low, ledger=replace(low.ledger, cash=1000))
assert check((Branch((down,), (forged,)),)) == 'INVALID_REPLAY'
"""
    )
    result = subprocess.run([sys.executable, "-I", "-c", code], capture_output=True,
                            text=True, timeout=10, check=False)
    assert result.returncode == 0, result.stderr
