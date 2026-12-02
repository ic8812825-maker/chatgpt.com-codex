#!/usr/bin/env python3
"""PLAN-014 robust interval bounds for the fixed T2 three-leg book.

Research-only symbolic/bounded-cashflow evaluator. It does not estimate broker
parameters, simulate execution, or change positions.
"""
from __future__ import annotations

from dataclasses import dataclass
from decimal import Decimal

D = Decimal
ZERO = D("0")


@dataclass(frozen=True)
class NetBounds:
    lower: Decimal
    upper: Decimal

    def __post_init__(self) -> None:
        if self.lower > self.upper:
            raise ValueError("lower bound cannot exceed upper bound")

    @property
    def guaranteed_nonnegative(self) -> bool:
        return self.lower >= ZERO

    @property
    def guaranteed_negative(self) -> bool:
        return self.upper < ZERO


def bound_net_result(
    gross_lower: Decimal,
    gross_upper: Decimal,
    incurred_cost_upper: Decimal,
    exit_cost_upper: Decimal,
    swap_lower: Decimal,
    swap_upper: Decimal,
    other_lower: Decimal,
    other_upper: Decimal,
) -> NetBounds:
    """Conservative interval for N=G-C_inc-C_exit+S+O.

    Cost inputs are upper bounds on non-negative account-currency costs.
    Swap and other cashflows are signed intervals. Bounds must cover the
    complete cumulative amount at the evaluated timestamp, not one-step costs.
    """
    values = (
        gross_lower, gross_upper, incurred_cost_upper, exit_cost_upper,
        swap_lower, swap_upper, other_lower, other_upper,
    )
    if any(not value.is_finite() for value in values):
        raise ValueError("all bounds must be finite Decimal values")
    if gross_lower > gross_upper or swap_lower > swap_upper or other_lower > other_upper:
        raise ValueError("invalid interval ordering")
    if incurred_cost_upper < ZERO or exit_cost_upper < ZERO:
        raise ValueError("cost upper bounds must be non-negative")
    return NetBounds(
        lower=(
            gross_lower - incurred_cost_upper - exit_cost_upper
            + swap_lower + other_lower
        ),
        upper=(
            gross_upper + swap_upper + other_upper
        ),
    )


def guaranteed_be_at(bounds: NetBounds) -> bool:
    """True only if every admissible net result at this point is >= 0."""
    return bounds.guaranteed_nonnegative


def guaranteed_crossing(
    start: NetBounds,
    end: NetBounds,
    *,
    path_is_continuous: bool,
) -> bool:
    """Robust crossing for every admissible realization, given continuity.

    Requires every admissible start result to be strictly negative and every
    admissible end result to be non-negative. Without continuity, endpoint
    signs alone do not establish an exact crossing time.
    """
    if not path_is_continuous:
        return False
    return start.guaranteed_negative and end.guaranteed_nonnegative
