#!/usr/bin/env python3
"""PLAN-040 exact discrete lot-grid optimization with fixed upstream L and R."""
from fractions import Fraction as F


def as_fraction(value):
    return value if isinstance(value, F) else F(str(value))


def coefficients(L, R, M, S):
    L, R, M, S = map(as_fraction, (L, R, M, S))
    D = M - S
    alpha, beta, gamma = D - R, L - D, L - R
    assert alpha + beta == gamma
    return {"D": D, "alpha": alpha, "beta": beta, "gamma": gamma}


def is_multiple(value, step):
    value, step = as_fraction(value), as_fraction(step)
    if step <= 0:
        raise ValueError("step must be positive")
    return (value / step).denominator == 1


def fixed_sum_candidates(L, R, Q, step):
    """Enumerate all positive grid pairs M,S with fixed Q and R<=M-S<=L."""
    L, R, Q, step = map(as_fraction, (L, R, Q, step))
    if step <= 0 or Q <= 0:
        raise ValueError("step and Q must be positive")
    n_fraction = Q / step
    if n_fraction.denominator != 1:
        raise ValueError("Q must be an exact multiple of step")
    n = n_fraction.numerator
    if n < 2:
        return []
    # M=m*step, S=(n-m)*step; both positive.
    pairs = []
    for m in range(1, n):
        s = n - m
        M, S = m * step, s * step
        D = M - S
        if R <= D <= L:
            c = coefficients(L, R, M, S)
            pairs.append({
                "M": M, "S": S, "D": D,
                "alpha": c["alpha"], "beta": c["beta"],
                "gamma": c["gamma"],
                "objective": min(c["alpha"], c["beta"]),
            })
    return pairs


def fixed_sum_optima(L, R, Q, step):
    candidates = fixed_sum_candidates(L, R, Q, step)
    if not candidates:
        return []
    best = max(row["objective"] for row in candidates)
    return [row for row in candidates if row["objective"] == best]


def verify():
    L, R = F(9, 10), F(1, 5)
    assert coefficients(L, R, F(4, 5), F(1, 5)) == {
        "D": F(3, 5), "alpha": F(2, 5),
        "beta": F(3, 10), "gamma": F(7, 10),
    }

    opt_001 = fixed_sum_optima(L, R, F(1), F(1, 100))
    assert len(opt_001) == 2
    assert {(x["M"], x["S"]) for x in opt_001} == {
        (F(77, 100), F(23, 100)),
        (F(78, 100), F(22, 100)),
    }
    assert all(x["objective"] == F(17, 50) for x in opt_001)

    opt_0005 = fixed_sum_optima(L, R, F(1), F(1, 200))
    assert len(opt_0005) == 1
    assert (opt_0005[0]["M"], opt_0005[0]["S"]) == (F(31, 40), F(9, 40))
    assert opt_0005[0]["objective"] == F(7, 20)

    # The continuous pair is not on a 0.01 grid, but is on a 0.005 grid.
    assert not (is_multiple(F(31, 40), F(1, 100))
                and is_multiple(F(9, 40), F(1, 100)))
    assert is_multiple(F(31, 40), F(1, 200))
    assert is_multiple(F(9, 40), F(1, 200))

    # Upstream boundary and strict-positive-T4 distinction.
    assert F(1, 5) <= F(1, 5) <= F(9, 10)
    assert F(1, 5) - R == 0
    assert F(9, 10) - F(1, 5) == F(7, 10)

    # Every feasible pair has positive gamma and nonnegative alpha/beta.
    for step in (F(1, 100), F(1, 200)):
        for row in fixed_sum_candidates(L, R, F(1), step):
            assert row["alpha"] >= 0
            assert row["beta"] >= 0
            assert row["gamma"] == F(7, 10)
    return opt_001, opt_0005


if __name__ == "__main__":
    a, b = verify()
    print("PLAN-040 exact Fraction checks: PASS")
    print("delta=0.01 optima:", a)
    print("delta=0.005 optimum:", b)
