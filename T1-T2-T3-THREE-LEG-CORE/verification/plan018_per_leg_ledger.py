#!/usr/bin/env python3
"""PLAN-018: per-leg Decimal gross ledger for the approved T1-T2 book.

Idealized research model only. No costs, executable quotes, FX or broker rules.
"""
from dataclasses import dataclass
from decimal import Decimal
from typing import Tuple

D = Decimal


@dataclass(frozen=True)
class Leg:
    name: str
    side: int  # BUY=+1, SELL=-1
    lots: Decimal
    entry: Decimal

    def pnl(self, mark: Decimal, money_per_point: Decimal) -> Decimal:
        return D(self.side) * self.lots * (mark - self.entry) * money_per_point


@dataclass(frozen=True)
class Ledger:
    branch: str
    legs: Tuple[Leg, Leg, Leg]
    closed_realized: Decimal
    open_total: Decimal
    full_total: Decimal
    p1: Decimal
    p2: Decimal
    mark: Decimal


def build_ledger(first_move: str, p1: Decimal, distance_a: Decimal,
                 directed_displacement: Decimal, money_per_point: Decimal) -> Ledger:
    """directed_displacement u=s*(P-P2); positive follows T1->T2."""
    if first_move not in ("UP", "DOWN"):
        raise ValueError("first_move must be UP or DOWN")
    if distance_a <= 0 or money_per_point <= 0:
        raise ValueError("A and money_per_point must be positive")
    s = D(1) if first_move == "UP" else D(-1)
    p2 = p1 + s * distance_a
    mark = p2 + s * directed_displacement

    # The retained original leg and the two T2 legs.
    legs = (
        Leg("retained_original_1.00", int(s), D("1.00"), p1),
        Leg("new_same_direction_0.20", int(s), D("0.20"), p2),
        Leg("new_counter_direction_0.90", int(-s), D("0.90"), p2),
    )
    per_leg = tuple(leg.pnl(mark, money_per_point) for leg in legs)
    open_total = sum(per_leg, D(0))

    # The initially opposite 1.00 leg is closed at P2; its realized gross
    # result is recorded separately and never included in OPEN.
    closed_realized = -distance_a * money_per_point
    full_total = closed_realized + open_total
    return Ledger(first_move, legs, closed_realized, open_total, full_total,
                  p1, p2, mark)


def formula_open(A: Decimal, u: Decimal, K: Decimal) -> Decimal:
    return K * (A + D("0.30") * u)


def formula_full(u: Decimal, K: Decimal) -> Decimal:
    return D("0.30") * K * u


def validate_identity(ledger: Ledger, A: Decimal, u: Decimal, K: Decimal) -> None:
    assert ledger.open_total == formula_open(A, u, K)
    assert ledger.full_total == formula_full(u, K)
