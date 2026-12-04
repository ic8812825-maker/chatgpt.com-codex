#!/usr/bin/env python3
"""Exact-rational regression checks for the unified five-scenario proof."""
from fractions import Fraction as F


def first_four(A, K, scenario, distance):
    A, K, d = map(F, (A, K, distance))
    if A <= 0 or K <= 0 or d < 0:
        raise ValueError("A and K must be positive; distance must be nonnegative")
    if scenario in (1, 3):
        if d > A:
            raise ValueError("retracement must not exceed A")
        return K * (A - F(3, 10) * d)
    if scenario in (2, 4):
        return K * (A + F(3, 10) * d)
    raise ValueError("scenario must be 1..4")


def fifth_stage(A, K, variant, distance):
    A, K, d = map(F, (A, K, distance))
    if A <= 0 or K <= 0 or d < 0:
        raise ValueError("A and K must be positive; distance must be nonnegative")
    if variant in (1, 3):
        if d >= A:  # T4 is excluded, not merely a low-price sample.
            raise ValueError("T4 is excluded from variants 1 and 3")
        opened = K * (F(9, 10) * (A - d) + F(8, 10) * d - F(2, 10) * d)
    elif variant in (2, 4):
        opened = K * (F(9, 10) * (A + d) - F(8, 10) * d + F(2, 10) * d)
    else:
        raise ValueError("variant must be 1..4")
    realized_t3 = -F(1, 5) * K * A
    return opened, realized_t3, opened + realized_t3


def verify():
    checks = 0
    for A in (F(1, 10), F(1), F(7, 3), F(500)):
        for K in (F(1, 100), F(2), F(53, 4)):
            # All four pre-T3 scenarios, including both closed endpoints
            # of the retracement interval and large continuation distances.
            for ratio in (F(0), F(1, 4), F(1, 2), F(3, 4), F(1)):
                for scenario in (1, 3):
                    pnl = first_four(A, K, scenario, A * ratio)
                    assert pnl >= F(7, 10) * K * A > 0
                    checks += 1
            for ratio in (F(0), F(1, 100), F(1), F(10), F(1000)):
                for scenario in (2, 4):
                    pnl = first_four(A, K, scenario, A * ratio)
                    assert pnl >= K * A > 0
                    checks += 1

            # T3 continuity: pre-reset scenario PnL equals post-reset stage
            # PnL at distance zero. Do not add these equal values together.
            for scenario, variant in ((1, 1), (1, 2), (3, 3), (3, 4)):
                pre_t3 = first_four(A, K, scenario, A)
                opened, realized, stage = fifth_stage(A, K, variant, F(0))
                assert pre_t3 == F(7, 10) * K * A
                assert opened == F(9, 10) * K * A
                assert realized == -F(2, 10) * K * A
                assert stage == pre_t3
                checks += 1

            # Return branches: strict T4 exclusion implies strict > 0.40 KA.
            for variant in (1, 3):
                for ratio in (F(0), F(1, 4), F(1, 2), F(9, 10), F(99, 100)):
                    opened, realized, stage = fifth_stage(A, K, variant, A * ratio)
                    assert opened > F(6, 10) * K * A
                    assert realized == -F(2, 10) * K * A
                    assert stage > F(4, 10) * K * A > 0
                    checks += 1

            # Continuation branches: no upper bound on the nonnegative distance.
            for variant in (2, 4):
                for ratio in (F(0), F(1, 100), F(1), F(10), F(1000)):
                    opened, realized, stage = fifth_stage(A, K, variant, A * ratio)
                    assert opened >= F(9, 10) * K * A
                    assert realized == -F(2, 10) * K * A
                    assert stage >= F(7, 10) * K * A > 0
                    checks += 1

    # Explicit mirror symmetry for equal normalized distances.
    for A in (F(1, 3), F(1), F(17)):
        for K in (F(1, 7), F(3)):
            for q in (F(0), F(1, 3), F(2, 3), F(99, 100)):
                assert first_four(A, K, 1, A*q) == first_four(A, K, 3, A*q)
                assert first_four(A, K, 2, A*q) == first_four(A, K, 4, A*q)
                checks += 2
            for q in (F(0), F(1, 3), F(2, 3), F(99, 100)):
                assert fifth_stage(A, K, 1, A*q) == fifth_stage(A, K, 3, A*q)
                checks += 1
            for q in (F(0), F(1, 3), F(2), F(100)):
                assert fifth_stage(A, K, 2, A*q) == fifth_stage(A, K, 4, A*q)
                checks += 1

    return checks


if __name__ == "__main__":
    print(f"PLAN-061 unified five-scenario Fraction checks: {verify()} checks; PASS")
