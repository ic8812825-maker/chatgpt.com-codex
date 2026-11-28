"""Independent analytical checks and defect characterizations. Audit only."""
from fractions import Fraction as F
from itertools import product
from pathlib import Path
import subprocess
import sys

import pytest

from reference.r9_grid_route import minimum_cost_route
from reference.r9_ledger import Ledger, Leg
from reference.r9_pareto_route import pareto_routes
from reference.r10_graph import audit_levels, freeze_graph
from reference.r10_replay import Checkpoint, Event, apply


def test_clean_phase_package_import_characterization():
    root = Path(__file__).resolve().parents[2]
    code = f"import sys; sys.path.insert(0, {str(root)!r}); import reference.r10_phase"
    result = subprocess.run(
        [sys.executable, "-I", "-c", code],
        capture_output=True, text=True, timeout=10, check=False,
    )
    assert result.returncode != 0
    assert "No module named 'r9_ledger'" in result.stderr


def test_inconsistent_checkpoint_history_characterization():
    mark = Event(1, "m", "MARK", 0, price=100)
    actual = apply(Checkpoint(Ledger(100, 100, 0, 110, 1, ()), frozenset()), mark)
    supplied = Checkpoint(Ledger(100, 1000, 0, 110, 1, ()), frozenset(), (mark,))
    assert actual.ledger.cash == 100
    assert apply(supplied, mark) is supplied
    assert supplied.ledger.cash == 1000


def test_distinct_ids_for_same_physical_fill_characterization():
    start = Checkpoint(Ledger(100, 100, 0, 110, 1, (Leg("B", 1, 90),)), frozenset({"B"}))
    first = apply(start, Event(1, "x", "CLOSE", 0, "B", F(1, 4), 100, 1))
    second = apply(first, Event(2, "y", "CLOSE", 0, "B", F(1, 4), 100, 1))
    assert (first.ledger.net, first.ledger.turnover, first.ledger.fees) == (F(3, 4), F(1, 4), 1)
    assert (second.ledger.net, second.ledger.turnover, second.ledger.fees) == (F(1, 2), F(1, 2), 2)


@pytest.mark.parametrize("amount", [True, 0.25, float("nan")])
def test_approximate_and_boolean_quantities_rejected(amount):
    with pytest.raises(TypeError):
        Event(1, "x", "CLOSE", 0, "B", amount, 100, 1)


def test_reserve_release_is_not_realized_income():
    start = Checkpoint(Ledger(100, 100, 3, 110, 1, (Leg("B", 1, 90),)), frozenset({"B"}))
    end = apply(start, Event(1, "m", "MARK", 1, price=100))
    assert end.ledger.cash == start.ledger.cash == 100
    assert end.ledger.equity == start.ledger.equity == 110
    assert (start.ledger.wealth, end.ledger.wealth) == (107, 109)


def test_normalizes_before_zero_depth_characterization():
    read = []

    def outcomes():
        for i in range(5):
            read.append(i)
            yield "s"

    audit_levels(("s",), (), {"s": {"a": outcomes()}}, 0)
    assert read == list(range(5))


def test_distinct_wrappers_share_source_characterization():
    source = iter(("t",))
    left = (item for item in source)
    right = (item for item in source)
    assert dict(freeze_graph({"s": {"left": left, "right": right}})["s"]) == {"left": ("t",)}


def exhaustive_frontier(nodes, start, target, fill, ticket, rate):
    metrics = set()

    def visit(path, cost, turn, peak):
        node = path[-1]
        if F(1, 2) + cost >= abs(node[0] - node[1]):
            return
        if node == target:
            metrics.add((cost, turn, len(path) - 1, peak))
            return
        for nxt in nodes:
            changes = [abs(x - y) for x, y in zip(node, nxt) if x != y]
            if nxt not in path and len(changes) == 1 and changes[0] <= fill:
                size = changes[0]
                visit(path + (nxt,), cost + ticket + rate * size, turn + size, max(peak, sum(nxt)))

    visit((start,), F(0), 0, sum(start))
    return {x for x in metrics if not any(y != x and all(a <= b for a, b in zip(y, x)) for y in metrics)}


@pytest.mark.parametrize("fill,ticket,rate", list(product((1, 2), (F(0), F(1, 2)), (F(0), F(1, 4)))))
def test_r9_vs_exhaustive_small_grid(fill, ticket, rate):
    nodes = tuple(n for n in product(range(4), repeat=2) if sum(n) <= 3)
    args = dict(gross_cap=3, max_fill=fill, deficit=F(1, 2), be_cap=1,
                unit_value=1, per_unit=rate, ticket=ticket)
    for start, target in product(nodes, repeat=2):
        expected = exhaustive_frontier(nodes, start, target, fill, ticket, rate)
        actual = pareto_routes(start, target, **args)
        assert {metrics for metrics, _ in actual} == expected
        best = minimum_cost_route(start, target, **args)
        assert (best[0] if best else None) == min((x[0] for x in expected), default=None)
