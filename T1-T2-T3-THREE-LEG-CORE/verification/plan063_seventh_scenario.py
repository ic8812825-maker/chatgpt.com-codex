#!/usr/bin/env python3
"""Exact-rational verifier for the isolated seventh-scenario proof (PLAN-063)."""
from fractions import Fraction as F

L = F(4, 5)       # retained main lot carried from T4
M = F(4, 5)       # new main lot opened at T5
S = F(1, 5)       # new small lot opened at T5


def seventh_scenario(A, K, branch, distance):
    """Return per-leg PnL, OPEN-7 and STAGE-7 for one of four branches.

    Branches 1/3: return T5 -> T6, with 0 <= x <= A.
    Branches 2/4: continuation beyond T5, with y >= 0.
    Branches 3/4 are exact BUY/SELL mirrors of branches 1/2.
    """
    A, K, d = map(F, (A, K, distance))
    if A <= 0 or K <= 0 or d < 0:
        raise ValueError("A and K must be positive; distance must be nonnegative")
    if branch not in (1, 2, 3, 4):
        raise ValueError("branch must be 1..4")

    if branch in (1, 3):
        if d > A:
            raise ValueError("return distance must satisfy 0 <= x <= A")
        retained = L * K * (A - d)
        new_main = M * K * d
        small = -S * K * d
    else:
        retained = L * K * (A + d)
        new_main = -M * K * d
        small = S * K * d

    opened = retained + new_main + small
    # No positions close before T6, so STAGE-7 equals OPEN-7.
    return retained, new_main, small, opened, opened


def t6_transition(A, K):
    """Exact T6 before/after ledger; realizes the small-leg loss once."""
    A, K = F(A), F(K)
    if A <= 0 or K <= 0:
        raise ValueError("A and K must be positive")
    before_open = M * K * A - S * K * A
    after_open = M * K * A
    realized_small = -S * K * A
    before_stage = before_open
    after_stage = after_open + realized_small
    return before_open, after_open, realized_small, before_stage, after_stage


def verify():
    checks = 0
    for A in (F(1, 10), F(1), F(7, 3), F(500)):
        for K in (F(1, 100), F(2), F(53, 4)):
            for ratio in (F(0), F(1, 4), F(1, 2), F(3, 4), F(1)):
                x = A * ratio
                for branch in (1, 3):
                    r, m, s, opened, stage = seventh_scenario(A, K, branch, x)
                    assert r + m + s == opened == stage
                    assert opened == K * (F(4, 5) * A - F(1, 5) * x)
                    assert opened >= F(3, 5) * K * A > 0
                    checks += 1

            for ratio in (F(0), F(1, 100), F(1), F(10), F(1000)):
                y = A * ratio
                for branch in (2, 4):
                    r, m, s, opened, stage = seventh_scenario(A, K, branch, y)
                    assert r + m + s == opened == stage
                    assert opened == K * (F(4, 5) * A + F(1, 5) * y)
                    assert opened >= F(4, 5) * K * A > 0
                    checks += 1

            for ratio in (F(0), F(1, 3), F(2, 3), F(1)):
                x = A * ratio
                assert seventh_scenario(A, K, 1, x) == seventh_scenario(A, K, 3, x)
                checks += 1
            for ratio in (F(0), F(1, 3), F(2), F(100)):
                y = A * ratio
                assert seventh_scenario(A, K, 2, y) == seventh_scenario(A, K, 4, y)
                checks += 1

            before, after, realized, stage_before, stage_after = t6_transition(A, K)
            assert before == F(3, 5) * K * A
            assert after == F(4, 5) * K * A
            assert realized == -F(1, 5) * K * A
            assert stage_before == stage_after == F(3, 5) * K * A
            checks += 1

    for bad in (F(-1), F(101, 100)):
        try:
            seventh_scenario(1, 1, 1, bad)
        except ValueError:
            checks += 1
        else:
            raise AssertionError("invalid return distance was accepted")
    for args in ((0, 1, 1, 0), (1, 0, 1, 0), (1, 1, 5, 0)):
        try:
            seventh_scenario(*args)
        except ValueError:
            checks += 1
        else:
            raise AssertionError("invalid input was accepted")
    return checks


if __name__ == "__main__":
    print(f"PLAN-063 seventh-scenario Fraction checks: {verify()} checks; PASS")
