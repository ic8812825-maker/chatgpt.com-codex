"""Trajectory metrics and Pareto filtering for research runs."""
from __future__ import annotations

from dataclasses import dataclass
from typing import Iterable, List, Sequence, Tuple


@dataclass(frozen=True)
class EquityPoint:
    step: int
    equity: float


@dataclass(frozen=True)
class TrajectoryMetrics:
    final_equity: float
    max_drawdown: float
    minimum_equity: float
    peak_equity: float
    observations: int


def calculate_drawdown(equity: Sequence[float]) -> TrajectoryMetrics:
    """Calculate peak-to-trough drawdown from a sequence of equity values."""
    if not equity:
        raise ValueError("equity sequence must not be empty")
    peak = equity[0]
    max_dd = 0.0
    minimum = equity[0]
    highest = equity[0]
    for value in equity:
        if value > peak:
            peak = value
        drawdown = peak - value
        if drawdown > max_dd:
            max_dd = drawdown
        minimum = min(minimum, value)
        highest = max(highest, value)
    return TrajectoryMetrics(
        final_equity=equity[-1],
        max_drawdown=max_dd,
        minimum_equity=minimum,
        peak_equity=highest,
        observations=len(equity),
    )


def dominates(
    a: Sequence[float],
    b: Sequence[float],
    *,
    maximize: Sequence[bool],
    tolerance: float = 1e-10,
) -> bool:
    """Return True when a Pareto-dominates b under explicit metric directions."""
    if len(a) != len(b) or len(a) != len(maximize):
        raise ValueError("metric vectors and maximize flags must have equal length")
    no_worse = True
    strictly_better = False
    for av, bv, is_max in zip(a, b, maximize):
        if is_max:
            if av < bv - tolerance:
                no_worse = False
                break
            if av > bv + tolerance:
                strictly_better = True
        else:
            if av > bv + tolerance:
                no_worse = False
                break
            if av < bv - tolerance:
                strictly_better = True
    return no_worse and strictly_better


def pareto_front(
    rows: Iterable[Tuple[str, Sequence[float]]],
    *,
    maximize: Sequence[bool],
) -> List[str]:
    """Return identifiers not dominated by another row."""
    materialized = list(rows)
    frontier: List[str] = []
    for i, (candidate_id, values) in enumerate(materialized):
        if not any(
            i != j and dominates(other_values, values, maximize=maximize)
            for j, (_, other_values) in enumerate(materialized)
        ):
            frontier.append(candidate_id)
    return frontier
