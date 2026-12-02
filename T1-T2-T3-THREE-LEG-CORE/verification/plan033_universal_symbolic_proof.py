#!/usr/bin/env python3
"""PLAN-033 exact-rational oracle for the universal four-scenario identity.

Only the three unchanged OPEN positions after T2 are evaluated.
The initially closed losing position is deliberately absent.
This verifier checks the algebraic identity numerically over exact rationals;
the universal proof itself is in reports/PLAN-033_UNIVERSAL_SYMBOLIC_PROOF.md.
"""
from fractions import Fraction as F


def evaluate(scenario, p1, A, K, distance):
    """Return (per_leg, total, closed_form) using exact rational arithmetic.

    distance is B for scenarios 1/3 and H for scenarios 2/4.
    """
    if scenario not in (1, 2, 3, 4):
        raise ValueError("scenario must be 1, 2, 3, or 4")
    p1, A, K, distance = map(F, (p1, A, K, distance))
    if A <= 0 or K <= 0 or distance < 0:
        raise ValueError("A and K must be positive; distance must be non-negative")
    is_return = scenario in (1, 3)
    if is_return and distance > A:
        raise ValueError("return distance B must not exceed A")

    s = F(1) if scenario in (1, 2) else F(-1)
    u = -distance if is_return else distance
    p2 = p1 + s * A
    mark = p2 + s * u

    # side * lots * (mark - entry) * K; only the three OPEN legs.
    legs = (
        s * F(1) * (mark - p1) * K,
        s * F(1, 5) * (mark - p2) * K,
        -s * F(9, 10) * (mark - p2) * K,
    )
    total = sum(legs, F(0))
    closed_form = K * (A + F(3, 10) * u)
    assert total == closed_form
    assert total > 0
    if is_return:
        assert total >= F(7, 10) * K * A
    else:
        assert total >= K * A
    return legs, total, closed_form


def run_exact_grid():
    count = 0
    p1_values = (F(0), F(1234567, 100), F(-98765, 7))
    a_values = (F(1, 10), F(1), F(75, 2), F(500), F(10000125, 1000))
    k_values = (F(1, 100), F(7, 10), F(2), F(53, 4))
    return_fractions = (F(0), F(1, 4), F(1, 2), F(3, 4), F(1))
    continuation_multiples = (F(0), F(1, 100), F(1, 10), F(1), F(5), F(25))
    for p1 in p1_values:
        for A in a_values:
            for K in k_values:
                for fraction in return_fractions:
                    up = evaluate(1, p1, A, K, A * fraction)
                    down = evaluate(3, p1, A, K, A * fraction)
                    assert up == down
                    count += 2
                for multiple in continuation_multiples:
                    up = evaluate(2, p1, A, K, A * multiple)
                    down = evaluate(4, p1, A, K, A * multiple)
                    assert up == down
                    count += 2
    return count


def verify_boundaries():
    A, K, p1 = F(500), F(2), F(12345, 7)
    t2 = evaluate(1, p1, A, K, F(0))
    t3 = evaluate(1, p1, A, K, A)
    cont = evaluate(2, p1, A, K, F(500))
    assert t2[1] == F(1000)
    assert t3[0] == (F(0), F(-200), F(900))
    assert t3[1] == F(700)
    assert cont[0] == (F(2000), F(200), F(-900))
    assert cont[1] == F(1300)
    return 3


if __name__ == "__main__":
    checks = run_exact_grid()
    controls = verify_boundaries()
    print(f"PLAN-033 exact Fraction checks: {checks}; boundary controls: {controls}; PASS")
