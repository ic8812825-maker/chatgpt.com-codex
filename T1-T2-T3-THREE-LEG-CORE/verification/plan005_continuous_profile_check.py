#!/usr/bin/env python3
"""Reproducible independent checks for PLAN-005's idealized three-leg profile.

Scope is deliberately limited to:
  * T1 -> T2, while only BUY 1.00 exists;
  * from T2 upward (unbounded x) for the three-leg book;
  * from T2 downward with 0 <= y < B (T3 is never sampled/reached).

No broker execution, spread, fees, swaps, margin, or live trading is modeled.
Run: python3 verification/plan005_continuous_profile_check.py
"""
from __future__ import annotations

import math

EPS = 1e-9
A = 100.0
B = 100.0
K = 2.5
D = 120.0
C = 5.0
H_RISE = D + C + 175.0  # Must exceed K*A to exercise a positive upward BE distance.
H_FALL = D + C  # Chosen below 0.70*K*B to exercise restricted recovery before T3.
N_RISE = 50_001
N_FALL = 10_001


def close(actual: float, expected: float, label: str) -> None:
    if not math.isclose(actual, expected, rel_tol=1e-11, abs_tol=EPS):
        raise AssertionError(f"{label}: actual={actual}, expected={expected}")


def pre_t2(q: float) -> tuple[float, float, float]:
    """Only L1 exists before T2; L2/L3 are not zero-valued open trades."""
    l1 = K * q
    return l1, l1, H_RISE - l1


def post_t2_rise(x: float) -> tuple[float, float, float, float, float]:
    l1 = K * (A + x)
    l2 = K * 0.20 * x
    l3 = -K * 0.90 * x
    full = l1 + l2 + l3
    aggregate = K * (A + 0.30 * x)
    restricted = l2 + l3
    return l1, l2, l3, full, restricted


def post_t2_fall(y: float) -> tuple[float, float, float, float, float]:
    if not (0.0 <= y < B):
        raise ValueError("falling branch domain must be 0 <= y < B; T3 excluded")
    l1 = K * (A - y)
    l2 = -K * 0.20 * y
    l3 = K * 0.90 * y
    full = l1 + l2 + l3
    aggregate = K * (A - 0.30 * y)
    restricted = l2 + l3
    return l1, l2, l3, full, restricted


def check_pre_t2() -> None:
    for i in range(10_001):
        q = A * i / 10_000
        l1, full, residual = pre_t2(q)
        close(full, K * q, "pre-T2 full book")
        close(residual, H_RISE - K * q, "pre-T2 full residual")
        # There are no L2/L3 trades on this interval.
        assert math.isfinite(l1)
    close(pre_t2(0.0)[1], 0.0, "T1 PnL")
    close(pre_t2(A)[1], K * A, "T2 left-limit PnL")


def check_t2_continuity() -> None:
    # Immediately before T2: only L1. Immediately after ideal fills at P2:
    # L2 and L3 both start at zero PnL, so the total remains K*A.
    before = pre_t2(A)[1]
    l1, l2, l3, full, restricted = post_t2_rise(0.0)
    close(l1, K * A, "T2 L1")
    close(l2, 0.0, "T2 L2 initial PnL")
    close(l3, 0.0, "T2 L3 initial PnL")
    close(full, before, "T2 continuity")
    close(restricted, 0.0, "T2 restricted bucket")
    close(1.00 + 0.20 - 0.90, 0.30, "net exposure")
    close(1.00 + 0.20 + 0.90, 2.10, "gross lots")


def check_rising_branch() -> None:
    for i in range(N_RISE):
        x = 1_000.0 * i / (N_RISE - 1)
        l1, l2, l3, full, restricted = post_t2_rise(x)
        close(full, K * (A + 0.30 * x), "rising aggregate")
        close(restricted, -0.70 * K * x, "rising restricted bucket")
        close(l1 + l2 + l3, full, "rising leg sum")
    # Exact branch slopes.
    h = 1e-5
    g0 = post_t2_rise(0.0)[3]
    gh = post_t2_rise(h)[3]
    r0 = post_t2_rise(0.0)[4]
    rh = post_t2_rise(h)[4]
    close((gh - g0) / h, 0.30 * K, "rising full slope")
    close((rh - r0) / h, -0.70 * K, "rising restricted slope")
    # FULL-BOOK BE is conditional on H > K*A; this test fixture is above T2 BE.
    x_be = (H_RISE - K * A) / (0.30 * K)
    close(H_RISE - K * (A + 0.30 * x_be), 0.0, "rising full-book residual at BE")
    assert x_be > 0.0


def check_falling_branch() -> None:
    # Use 10,001 strictly interior points; y=B is intentionally excluded.
    for i in range(N_FALL):
        y = B * i / (N_FALL + 1)
        l1, l2, l3, full, restricted = post_t2_fall(y)
        close(full, K * (A - 0.30 * y), "falling aggregate")
        close(restricted, 0.70 * K * y, "falling restricted bucket")
        close(l1 + l2 + l3, full, "falling leg sum")
        assert y < B
    h = 1e-5
    g0 = post_t2_fall(0.0)[3]
    gh = post_t2_fall(h)[3]
    r0 = post_t2_fall(0.0)[4]
    rh = post_t2_fall(h)[4]
    close((gh - g0) / h, -0.30 * K, "falling full slope")
    close((rh - r0) / h, 0.70 * K, "falling restricted slope")
    # Restricted recovery reaches zero strictly before T3 only for H < 0.70*K*B.
    y_be = H_FALL / (0.70 * K)
    assert H_FALL < 0.70 * K * B
    assert 0.0 < y_be < B
    close(H_FALL - 0.70 * K * y_be, 0.0, "restricted residual at BE")
    # FULL-BOOK residual can re-cross zero on the fall only if this level is < B.
    y_rebreak = (K * A - H_FALL) / (0.30 * K)
    if 0.0 < y_rebreak < B:
        close(H_FALL - K * A + 0.30 * K * y_rebreak, 0.0, "full-book rebreak")


def check_geometry_boundary() -> None:
    # Local full-book PnL is zero at y/A = 10/3 for N=0.30.
    y_zero = A / 0.30
    close(y_zero / A, 10.0 / 3.0, "geometry threshold")
    if B / A > 10.0 / 3.0:
        assert y_zero < B
    else:
        assert y_zero >= B


def main() -> None:
    check_pre_t2()
    check_t2_continuity()
    check_rising_branch()
    check_falling_branch()
    check_geometry_boundary()
    print("PASS: PLAN-005 idealized profile checks")
    print(f"pre-T2 samples: 10001; rising samples: {N_RISE}; falling samples: {N_FALL} (all y < B)")
    print("Scope: T1->T2; T2 upward; T2 downward strictly before T3. No broker/execution claims.")


if __name__ == "__main__":
    main()
