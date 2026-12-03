#!/usr/bin/env python3
"""Independent exact-rational ledger checks for PLAN-042 (independent R and S)."""
from fractions import Fraction as F


def ledger(L, R, M, S, A, K, variant, distance):
    L, R, M, S, A, K, q = map(F, (L, R, M, S, A, K, distance))
    if min(L, R, M, S, A, K) <= 0 or q < 0:
        raise ValueError("L,R,M,S,A,K must be positive; distance nonnegative")
    if variant not in (1, 2, 3, 4):
        raise ValueError("variant must be 1..4")

    realized = -R * K * A
    alpha = M - S - R
    beta = L + S - M
    gamma = L - R
    assert alpha + beta == gamma

    if variant in (1, 3):
        # q is x, distance from T3 toward T4; T4 itself is excluded.
        if q >= A:
            raise ValueError("return branch requires 0 <= x < A")
        legs = (L * K * (A - q), M * K * q, -S * K * q)
        opened = sum(legs, F(0))
        stage_from_ledger = opened + realized
        stage_from_coefficients = K * (alpha * A + beta * (A - q))
    else:
        # q is y, continuation distance beyond T3.
        legs = (L * K * (A + q), -M * K * q, S * K * q)
        opened = sum(legs, F(0))
        stage_from_ledger = opened + realized
        stage_from_coefficients = K * (gamma * A + beta * q)

    assert len(legs) == 3
    assert opened == sum(legs, F(0))
    assert stage_from_ledger == opened - R * K * A
    assert stage_from_ledger == stage_from_coefficients
    return legs, opened, realized, stage_from_ledger


def positivity_condition(L, R, M, S):
    L, R, M, S = map(F, (L, R, M, S))
    return L > R and R + S <= M <= L + S


def verify():
    checks = 0
    # Unequal R/S examples include both sides of the admissible coefficient region.
    cases = (
        (F(9,10), F(1,5), F(7,10), F(1,10)),   # interior
        (F(9,10), F(1,5), F(3,10), F(1,10)),   # alpha = 0 boundary
        (F(9,10), F(1,5), F(1), F(1,5)),       # beta = 0 boundary
        (F(9,10), F(1,5), F(1,5), F(1,10)),   # alpha < 0
        (F(9,10), F(1,5), F(11,10), F(1,5)),  # beta < 0
        (F(1,5), F(1,5), F(2,5), F(1,5)),     # gamma = 0
    )
    A, K = F(7,3), F(11,5)
    for L, R, M, S in cases:
        xs = (F(0), A/3, A-F(1,1000))
        ys = (F(0), F(1,7), A, F(100))
        for v in (1, 3):
            for x in xs:
                legs, opened, realized, stage = ledger(L,R,M,S,A,K,v,x)
                assert opened == sum(legs, F(0))
                assert realized == -R*K*A
                assert stage == opened + realized
                checks += 1
        for v in (2, 4):
            for y in ys:
                legs, opened, realized, stage = ledger(L,R,M,S,A,K,v,y)
                assert opened == sum(legs, F(0))
                assert realized == -R*K*A
                assert stage == opened + realized
                checks += 1

        condition = positivity_condition(L,R,M,S)
        alpha, beta, gamma = M-S-R, L+S-M, L-R
        assert condition == (gamma > 0 and alpha >= 0 and beta >= 0)
        checks += 1

    # Domain guards: x=A (touching T4) is excluded; y=0 is included.
    try:
        ledger(F(9,10),F(1,5),F(7,10),F(1,10),A,K,1,A)
    except ValueError:
        checks += 1
    else:
        raise AssertionError("x=A must be rejected")
    for v in (2,4):
        ledger(F(9,10),F(1,5),F(7,10),F(1,10),A,K,v,F(0))
        checks += 1

    # R=S specialization must reproduce PLAN-036 coefficients.
    L,R,S,M = F(9,10),F(1,5),F(1,5),F(4,5)
    assert M-S-R == M-2*S
    assert L-R == L-S
    checks += 2
    return checks


if __name__ == "__main__":
    print(f"PLAN-042 independent ledger consistency: {verify()} checks; PASS")
