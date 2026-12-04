#!/usr/bin/env python3
"""Exact-rational verifier for the isolated sixth-scenario proof (PLAN-062)."""
from fractions import Fraction as F

L = F(4, 5)       # retained main lot: 0.80
M = F(4, 5)       # new main lot: 0.80
S = F(1, 5)       # new small lot: 0.20


def sixth_scenario(A, K, branch, distance):
    """Return per-leg PnL, OPEN-6 and STAGE-6 for one of four branches.

    branch 1/3: return T4 -> T5, distance x in [0,A].
    branch 2/4: continuation beyond T4, distance y >= 0.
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
    # No positions are closed between T4 and T5; therefore stage equals OPEN.
    stage = opened
    return retained, new_main, small, opened, stage


def t5_transition(A, K):
    """Exact T5 before/after ledger; includes only the sixth-scenario close."""
    A, K = F(A), F(K)
    if A <= 0 or K <= 0:
        raise ValueError("A and K must be positive")
    before_open = F(0) + M * K * A - S * K * A
    after_open = M * K * A
    realized_small = -S * K * A
    before_stage = before_open
    after_stage = after_open + realized_small
    return before_open, after_open, realized_small, before_stage, after_stage


def verify():
    checks = 0
    for A in (F(1, 10), F(1), F(7, 3), F(500)):
        for K in (F(1, 100), F(2), F(53, 4)):
            # Return branches include both T4 and T5 endpoints.
            for ratio in (F(0), F(1, 4), F(1, 2), F(3, 4), F(1)):
                x = A * ratio
                for branch in (1, 3):
                    r, m, s, opened, stage = sixth_scenario(A, K, branch, x)
                    assert r + m + s == opened == stage
                    assert opened >= F(3, 5) * K * A > 0
                    checks += 1

            # Continuation branches have no upper distance bound.
            for ratio in (F(0), F(1, 100), F(1), F(10), F(1000)):
                y = A * ratio
                for branch in (2, 4):
                    r, m, s, opened, stage = sixth_scenario(A, K, branch, y)
                    assert r + m + s == opened == stage
                    assert opened >= F(4, 5) * K * A > 0
                    checks += 1

            # Exact boundary minima and mirrored branch identities.
            for ratio in (F(0), F(1, 3), F(2, 3), F(1)):
                x = A * ratio
                assert sixth_scenario(A, K, 1, x) == sixth_scenario(A, K, 3, x)
                checks += 1
            for ratio in (F(0), F(1, 3), F(2), F(100)):
                y = A * ratio
                assert sixth_scenario(A, K, 2, y) == sixth_scenario(A, K, 4, y)
                checks += 1

            # T5 continuity: small-leg floating loss becomes realized once.
            before, after, realized, stage_before, stage_after = t5_transition(A, K)
            assert before == F(3, 5) * K * A
            assert after == F(4, 5) * K * A
            assert realized == -F(1, 5) * K * A
            assert stage_before == stage_after == F(3, 5) * K * A
            checks += 1

    # Domain and invalid-parameter guards.
    for bad in (F(-1), F(101, 100)):
        try:
            sixth_scenario(F(1), F(1), 1, bad)
        except ValueError:
            checks += 1
        else:
            raise AssertionError("invalid return distance was accepted")
    for args in ((0, 1, 1, 0), (1, 0, 1, 0), (1, 1, 5, 0)):
        try:
            sixth_scenario(*args)
        except ValueError:
            checks += 1
        else:
            raise AssertionError("invalid input was accepted")

    return checks


if __name__ == "__main__":
    print(f"PLAN-062 sixth-scenario Fraction checks: {verify()} checks; PASS")
