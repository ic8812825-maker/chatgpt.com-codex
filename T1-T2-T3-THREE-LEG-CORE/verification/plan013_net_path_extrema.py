#!/usr/bin/env python3
"""PLAN-013 synthetic net-path evaluator; no broker/live integration."""
from __future__ import annotations

from dataclasses import dataclass
from decimal import Decimal
from typing import Sequence

D = Decimal
ZERO = D("0")


@dataclass(frozen=True)
class PathPoint:
    label: str
    mid: Decimal
    spread: Decimal
    mark_fx: Decimal
    incurred_costs: Decimal
    estimated_exit_costs: Decimal
    swap_cashflow: Decimal = ZERO
    other_cashflow: Decimal = ZERO

    def validate(self) -> None:
        if self.mid <= ZERO or self.spread < ZERO or self.mark_fx <= ZERO:
            raise ValueError("mid/FX must be positive and spread non-negative")
        if self.incurred_costs < ZERO or self.estimated_exit_costs < ZERO:
            raise ValueError("costs must be non-negative")


@dataclass(frozen=True)
class NetPoint:
    label: str
    gross: Decimal
    net: Decimal


@dataclass(frozen=True)
class Extrema:
    minimum: NetPoint
    maximum: NetPoint
    local_minima: tuple[NetPoint, ...]
    local_maxima: tuple[NetPoint, ...]
    zero_crossings: tuple[tuple[str, str], ...]


def evaluate_four_leg_ledger_path(
    first_move_direction: int,
    p1: Decimal,
    p2: Decimal,
    k: Decimal,
    retained_entry: Decimal,
    aligned_entry: Decimal,
    counter_entry: Decimal,
    closed_leg_exit_fx: Decimal,
    points: Sequence[PathPoint],
) -> tuple[NetPoint, ...]:
    """Evaluate the realized closed leg plus the three unchanged open legs.

    The retained and aligned legs follow the first move direction (1.00, 0.20);
    the counter leg is opposite (0.90). BUY liquidates at Bid, SELL at Ask.
    Costs are account-currency cash amounts supplied per timestamp and are not
    re-derived from broker schedules. No positions are opened/closed in-path.
    """
    if first_move_direction not in (-1, 1):
        raise ValueError("first_move_direction must be +1 or -1")
    if p1 <= ZERO or p2 <= ZERO or k <= ZERO or p1 == p2:
        raise ValueError("p1/p2/k must be positive and p1 must differ from p2")
    if closed_leg_exit_fx <= ZERO:
        raise ValueError("closed-leg exit FX at T2 must be positive")
    actual_direction = 1 if p2 > p1 else -1
    if actual_direction != first_move_direction:
        raise ValueError("first_move_direction disagrees with P2-P1")
    if not points:
        raise ValueError("at least one path point is required")

    # The original opposite-side 1.00 leg is closed at T2 and must realize a loss.
    closed_gross_quote = D(-first_move_direction) * (p2 - p1) * k
    if closed_gross_quote >= ZERO:
        raise ValueError("closed original leg must realize a gross loss")

    result: list[NetPoint] = []
    for point in points:
        point.validate()
        bid = point.mid - point.spread / D("2")
        ask = point.mid + point.spread / D("2")
        if bid <= ZERO:
            raise ValueError("Bid must remain positive")
        # Both branches: retained 1.00 and new 0.20 are aligned; new 0.90 is counter.
        aligned_liquidation = bid if first_move_direction == 1 else ask
        counter_liquidation = ask if first_move_direction == 1 else bid
        aligned_sign = D(first_move_direction)
        counter_sign = D(-first_move_direction)
        floating_quote = (
            aligned_sign * D("1.00") * (aligned_liquidation - retained_entry)
            + aligned_sign * D("0.20") * (aligned_liquidation - aligned_entry)
            + counter_sign * D("0.90") * (counter_liquidation - counter_entry)
        ) * k * point.mark_fx
        # The T2 realized leg is converted once at its close-time FX, not re-marked.
        realized_closed = closed_gross_quote * closed_leg_exit_fx
        gross = realized_closed + floating_quote
        net = (
            gross - point.incurred_costs - point.estimated_exit_costs
            + point.swap_cashflow + point.other_cashflow
        )
        result.append(NetPoint(point.label, gross, net))
    return tuple(result)


def inspect_extrema(path: Sequence[NetPoint]) -> Extrema:
    if not path:
        raise ValueError("path cannot be empty")
    local_minima: list[NetPoint] = []
    local_maxima: list[NetPoint] = []
    for i in range(1, len(path) - 1):
        before, current, after = path[i - 1], path[i], path[i + 1]
        if current.net < before.net and current.net < after.net:
            local_minima.append(current)
        if current.net > before.net and current.net > after.net:
            local_maxima.append(current)
    crossings: list[tuple[str, str]] = []
    for left, right in zip(path, path[1:]):
        if (left.net < ZERO < right.net) or (right.net < ZERO < left.net):
            crossings.append((left.label, right.label))
    return Extrema(
        min(path, key=lambda p: p.net),
        max(path, key=lambda p: p.net),
        tuple(local_minima),
        tuple(local_maxima),
        tuple(crossings),
    )


def net_step_deltas(path: Sequence[NetPoint]) -> tuple[Decimal, ...]:
    return tuple(right.net - left.net for left, right in zip(path, path[1:]))


def demo() -> None:
    # Deliberately synthetic path: rising gross component, variable costs create
    # an interior net trough. This demonstrates why gross monotonicity is not enough.
    p1, p2, k = D("100"), D("110"), D("1")
    rows = (
        PathPoint("T2", D("110"), D("0.02"), D("1"), D("1"), D("0.3")),
        PathPoint("H1", D("111"), D("0.02"), D("1"), D("1.2"), D("0.3")),
        PathPoint("H2", D("112"), D("0.02"), D("1"), D("4"), D("0.3")),
        PathPoint("H3", D("113"), D("0.02"), D("1"), D("1.3"), D("0.3")),
    )
    path = evaluate_four_leg_ledger_path(1, p1, p2, k, p1, p2, p2, D("1"), rows)
    extrema = inspect_extrema(path)
    assert path[-1].gross > path[0].gross
    assert extrema.minimum.label == "H2"
    assert extrema.local_minima == (path[2],)


if __name__ == "__main__":
    demo()
    print("PLAN-013 NET PATH DEMO PASS — synthetic fixture only; not broker validated")
