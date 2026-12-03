#!/usr/bin/env python3
"""PLAN-036 exact-rational checks for exactly three post-T3 open positions.

This verifier is parameterized by L/M/S. It models no fourth leg, no post-T3
orders, and excludes the first losing position closed at T2.
"""
from fractions import Fraction as F


def evaluate(variant, L, M, S, A, K, distance):
    """Return (three_open_leg_pnls, realized_t3, open_gross, stage_total).

    Variants 1/3: distance=x toward T4, 0 <= x < A.
    Variants 2/4: distance=y continuing beyond T3, y >= 0.
    """
    if variant not in (1, 2, 3, 4):
        raise ValueError("variant must be 1, 2, 3, or 4")
    L, M, S, A, K, q = map(F, (L, M, S, A, K, distance))
    if min(L, M, S, A, K) <= 0 or q < 0:
        raise ValueError("lots, A, K must be positive; distance non-negative")
    if variant in (1, 3) and q >= A:
        raise ValueError("T4 is excluded: toward-T4 distance must be < A")

    if variant in (1, 3):
        x = q
        legs = (L * K * (A - x), M * K * x, -S * K * x)
    else:
        y = q
        legs = (L * K * (A + y), -M * K * y, S * K * y)

    realized = -S * K * A
    opened = sum(legs, F(0))
    stage = opened + realized

    alpha = M - 2 * S
    beta = L + S - M
    gamma = L - S
    expected_open = (
        K * (L * (A - q) + (M - S) * q)
        if variant in (1, 3)
        else K * (L * (A + q) + (S - M) * q)
    )
    expected_stage = (
        K * (alpha * A + beta * (A - q))
        if variant in (1, 3)
        else K * (gamma * A + beta * q)
    )
    assert len(legs) == 3
    assert opened == expected_open
    assert stage == expected_stage
    return legs, realized, opened, stage


def parameter_sets():
    return {
        "baseline": (F(9, 10), F(4, 5), F(1, 5)),
        "A": (F(4), F(7, 2), F(3, 2)),
        "B": (F(5), F(9, 2), F(2)),
        "C": (F(6), F(5), F(2)),
        "D": (F(8), F(7), F(3)),
        "E": (F(8), F(8), F(3)),
        "F": (F(10), F(10), F(4)),
        "G": (F(12), F(12), F(5)),
    }


def verify_parameter_sets():
    A, K = F(500), F(2)
    checks = 0
    for name, (L, M, S) in parameter_sets().items():
        alpha, beta, gamma = M - 2 * S, L + S - M, L - S
        assert L > S, name
        assert M > 2 * S, name
        assert M < L + S, name
        assert alpha + beta == gamma, name
        assert L + M + S > 0, name
        for variant in (1, 2, 3, 4):
            for q in ((F(0), A / 4, A / 2, 99 * A / 100)
                      if variant in (1, 3)
                      else (F(0), A / 100, A, 10 * A, 1000 * A)):
                result = evaluate(variant, L, M, S, A, K, q)
                assert result[3] > 0, (name, variant, q, result)
                assert len(result[0]) == 3
                checks += 1
        # T3 control and asymptotic (not attained) T4 limit.
        t3 = evaluate(1, L, M, S, A, K, F(0))
        assert t3[3] == gamma * K * A
        near = evaluate(1, L, M, S, A, K, A * F(999999, 1000000))
        assert near[3] > alpha * K * A
        assert near[3] - alpha * K * A == beta * K * A * F(1, 1000000)
        checks += 3
    return checks


def verify_exact_boundary_conditions():
    A, K = F(10), F(2)
    # M=2S: strictly positive at every allowed d>0, but infimum at T4 is zero.
    L, S, M = F(5), F(2), F(4)
    for d in (F(10), F(1), F(1, 1000)):
        stage = evaluate(1, L, M, S, A, K, A - d)[3]
        assert stage == K * (L - S) * d
        assert stage > 0
    # M<2S: sufficiently close to T4 produces a negative result.
    bad_low = evaluate(1, F(5), F(39, 10), F(2), A, K, F(9999, 1000))[3]
    assert bad_low < 0
    # M>L+S: sufficiently large continuation produces a negative result.
    bad_high = evaluate(2, F(5), F(8), F(2), A, K, F(100))[3]
    assert bad_high < 0
    # M=L+S: beta=0; continuation stage remains constant.
    L, S, M = F(5), F(2), F(7)
    at_zero = evaluate(2, L, M, S, A, K, F(0))[3]
    far = evaluate(2, L, M, S, A, K, F(100000))[3]
    assert at_zero == far == K * (L - S) * A
    return 6


if __name__ == "__main__":
    p = verify_parameter_sets()
    b = verify_exact_boundary_conditions()
    print(f"PLAN-036 exact Fraction checks: {p} parameter/path checks; "
          f"{b} boundary checks; PASS")
