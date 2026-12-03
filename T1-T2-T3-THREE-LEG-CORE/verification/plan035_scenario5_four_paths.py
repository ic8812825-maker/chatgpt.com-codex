#!/usr/bin/env python3
"""PLAN-035 exact-rational verifier for the four post-T3 Scenario-5 paths.

Only the three positions remaining after the user-specified T3 operations are
included in OPEN gross. The losing position closed earlier in T2 is excluded.
No post-T3 orders or closes are modeled.
"""
from fractions import Fraction as F


TOWARD_T4 = (1, 3)
CONTINUATION = (2, 4)


def evaluate(variant, A, K, distance):
    """Return (per_leg_open, realized_t3, open_gross, stage_total).

    Variants 1/3: distance=x, 0 <= x < A, movement toward but not touching T4.
    Variants 2/4: distance=y, y >= 0, continuation half-line.
    """
    if variant not in (1, 2, 3, 4):
        raise ValueError("variant must be 1, 2, 3, or 4")
    A, K, d = map(F, (A, K, distance))
    if A <= 0 or K <= 0 or d < 0:
        raise ValueError("A and K must be positive; distance must be non-negative")
    if variant in TOWARD_T4 and d >= A:
        raise ValueError("T4 must not be touched: toward-T4 distance must be < A")

    if variant == 1:
        # SELL 0.90 @ T3+A; BUY 0.80 @ T3; SELL 0.20 @ T3.
        legs = (F(9, 10) * K * (A - d), F(4, 5) * K * d, -F(1, 5) * K * d)
        realized = -F(1, 5) * K * A
    elif variant == 2:
        # SELL 0.90 @ T3+A; BUY 0.80 @ T3; SELL 0.20 @ T3.
        legs = (F(9, 10) * K * (A + d), -F(4, 5) * K * d, F(1, 5) * K * d)
        realized = -F(1, 5) * K * A
    elif variant == 3:
        # BUY 0.90 @ T3-A; SELL 0.80 @ T3; BUY 0.20 @ T3.
        legs = (F(9, 10) * K * (A - d), F(4, 5) * K * d, -F(1, 5) * K * d)
        realized = -F(1, 5) * K * A
    else:
        # BUY 0.90 @ T3-A; SELL 0.80 @ T3; BUY 0.20 @ T3.
        legs = (F(9, 10) * K * (A + d), -F(4, 5) * K * d, F(1, 5) * K * d)
        realized = -F(1, 5) * K * A

    opened = sum(legs, F(0))
    stage = opened + realized
    expected_open = K * (F(9, 10) * A + (F(-3, 10) if variant in TOWARD_T4 else F(3, 10)) * d)
    expected_stage = expected_open - F(1, 5) * K * A
    assert opened == expected_open
    assert stage == expected_stage
    assert opened > 0 and stage > 0
    if variant in TOWARD_T4:
        assert opened > F(3, 5) * K * A
        assert stage > F(2, 5) * K * A
    else:
        assert opened >= F(9, 10) * K * A
        assert stage >= F(7, 10) * K * A
    return legs, realized, opened, stage


def run_exact_grid():
    count = 0
    a_values = (F(1, 10), F(1), F(7, 3), F(500), F(100001, 100))
    k_values = (F(1, 100), F(7, 10), F(2), F(53, 4))
    toward = tuple(F(n, 100) for n in range(100))
    continuation = (F(0), F(1, 100), F(1, 4), F(1, 2), F(1), F(3), F(10), F(1000))
    for A in a_values:
        for K in k_values:
            for d in toward:
                v1 = evaluate(1, A, K, A * d)
                v3 = evaluate(3, A, K, A * d)
                assert v1 == v3
                count += 2
            for h in continuation:
                v2 = evaluate(2, A, K, A * h)
                v4 = evaluate(4, A, K, A * h)
                assert v2 == v4
                count += 2
    return count


def verify_oscillating_paths():
    """Check path independence and exact recovery on revisiting price levels."""
    A, K = F(500), F(2)
    # Each sequence is a valid sequence of distances from T3. Repeated
    # distances must reproduce exactly the same per-leg and aggregate PnL.
    paths = {
        1: (F(0), F(7, 10) * A, F(1, 5) * A, F(4, 5) * A, F(1, 5) * A, F(0)),
        2: (F(0), F(1, 2) * A, F(1, 10) * A, F(2) * A, F(1, 10) * A, F(0)),
        3: (F(0), F(7, 10) * A, F(1, 5) * A, F(4, 5) * A, F(1, 5) * A, F(0)),
        4: (F(0), F(1, 2) * A, F(1, 10) * A, F(2) * A, F(1, 10) * A, F(0)),
    }
    checks = 0
    for variant, distances in paths.items():
        seen = {}
        for d in distances:
            current = evaluate(variant, A, K, d)
            if d in seen:
                assert current == seen[d]
            else:
                seen[d] = current
            checks += 1
        assert evaluate(variant, A, K, F(0))[2:] == (F(9, 10) * K * A, F(7, 10) * K * A)
    return checks


def verify_boundaries():
    A, K = F(500), F(2)
    for variant in (1, 3):
        near = evaluate(variant, A, K, F(99, 100) * A)
        assert near[2] == F(603)
        assert near[3] == F(403)
        try:
            evaluate(variant, A, K, A)
        except ValueError:
            pass
        else:
            raise AssertionError("T4 boundary must be excluded")
    for variant in (2, 4):
        at_t3 = evaluate(variant, A, K, F(0))
        assert at_t3[2:] == (F(900), F(700))
    return 6


if __name__ == "__main__":
    grid = run_exact_grid()
    paths = verify_oscillating_paths()
    boundaries = verify_boundaries()
    print(
        "PLAN-035 exact Fraction verification: "
        f"{grid} grid checks; {paths} oscillating-path checks; "
        f"{boundaries} boundary checks; PASS"
    )
