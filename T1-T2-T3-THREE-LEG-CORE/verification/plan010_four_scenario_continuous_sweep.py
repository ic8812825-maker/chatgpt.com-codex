#!/usr/bin/env python3
"""PLAN-010 independent continuous sweep for the four T1-T2-T3 scenarios.

Research-only idealized gross-PnL model. No broker execution or live trading.
Run: python3 verification/plan010_four_scenario_continuous_sweep.py
"""
from __future__ import annotations

from itertools import product

TOL = 1e-10
POINTS = 1001


def gross_ledger(s: int, a: float, x: float, k: float) -> float:
    """Full realized + floating gross ledger after T2."""
    return (
        -k * a                         # realized loss on closed original leg
        + k * (a + s * x)              # retained original winning leg
        + 0.20 * k * s * x             # new 0.20 leg, aligned with T1->T2
        - 0.90 * k * s * x             # new 0.90 leg, opposite to T1->T2
    )


def close_form(s: int, x: float, k: float) -> float:
    return 0.30 * k * s * x


def market_exposure(s: int) -> tuple[str, float]:
    """Return human-readable market side and positive lot volume."""
    if s == 1:
        return ("BUY", 0.30)
    if s == -1:
        return ("SELL", 0.30)
    raise ValueError("s must be +1 or -1")


def assert_close(actual: float, expected: float, context: str) -> None:
    if abs(actual - expected) > TOL * max(1.0, abs(expected)):
        raise AssertionError(
            f"{context}: actual={actual:.16g}, expected={expected:.16g}"
        )


def run() -> None:
    assertions = 0
    max_abs_error = 0.0
    branch_summary = {}

    # Independent positive parameter grids; no assumption A=B or H=B.
    a_values = (0.01, 0.5, 1.0, 17.3, 100.0)
    b_values = (0.001, 0.1, 0.5, 2.0, 50.0)
    h_values = (0.001, 0.1, 1.0, 25.0)
    k_values = (0.01, 1.0, 123.45)

    for s in (-1, 1):
        side, volume = market_exposure(s)
        assert side == ("BUY" if s == 1 else "SELL")
        assert volume == 0.30
        assertions += 2

        # Oriented position quantities yield Q_directional=+0.30 in both branches.
        q_directional = s * (s * 1.00 + s * 0.20 - s * 0.90)
        assert_close(q_directional, 0.30, f"Q_directional, s={s}")
        assertions += 1

        count = 0
        for a, b, h, k in product(a_values, b_values, h_values, k_values):
            # Scenario 1/3: reversal against the first leg.
            # s=+1: x=-B*t and T3=P2-B.
            # s=-1: x=+B*t and T3=P2+B.
            for i in range(POINTS):
                t = i / (POINTS - 1)
                x = -s * b * t
                actual = gross_ledger(s, a, x, k)
                expected = -0.30 * k * b * t
                assert_close(actual, expected, f"reversal s={s}, A={a}, B={b}, K={k}, t={t}")
                max_abs_error = max(max_abs_error, abs(actual - expected))
                count += 1
                assertions += 1

            # Scenario 2/4: continuation in the first-leg direction to the
            # defined control point P2+s*H. No movement beyond that endpoint.
            for i in range(POINTS):
                t = i / (POINTS - 1)
                x = s * h * t
                actual = gross_ledger(s, a, x, k)
                expected = 0.30 * k * h * t
                assert_close(actual, expected, f"continuation s={s}, A={a}, H={h}, K={k}, t={t}")
                max_abs_error = max(max_abs_error, abs(actual - expected))
                count += 1
                assertions += 1

            # Endpoint checks, explicitly naming all four geometric cases.
            reversal_endpoint = gross_ledger(s, a, -s * b, k)
            continuation_endpoint = gross_ledger(s, a, s * h, k)
            assert_close(reversal_endpoint, -0.30 * k * b, f"T3 endpoint s={s}")
            assert_close(continuation_endpoint, 0.30 * k * h, f"BE endpoint s={s}")
            assertions += 2

        branch_summary[side] = {
            "market_exposure": f"{side} 0.30",
            "Q_directional": "+0.30",
            "sampled_points": count,
        }

    print("PLAN-010 PASS — idealized gross ledger only")
    print(f"assertions={assertions}")
    print(f"max_abs_error={max_abs_error:.12g}")
    print(f"points_per_segment={POINTS}")
    print(f"parameter_grid=A:{len(a_values)},B:{len(b_values)},H:{len(h_values)},K:{len(k_values)}")
    print(f"branches={branch_summary}")
    print("T3 geometry: s=+1 -> P2-B; s=-1 -> P2+B")
    print("BE continuation: s=+1 -> P2+H; s=-1 -> P2-H")
    print("LIMITS: no Bid/Ask, fills, spread, commissions, swap, slippage, FX, margin or stop-out.")


if __name__ == "__main__":
    run()
