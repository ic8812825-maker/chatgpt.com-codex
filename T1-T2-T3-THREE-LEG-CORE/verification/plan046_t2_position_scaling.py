#!/usr/bin/env python3
"""PLAN-046 exact Fraction verifier for T2 saved-winner lot scaling."""
from fractions import Fraction as F


def q(value):
    return value if isinstance(value, F) else F(str(value))


def sized_lots(L, rho="0.20", eta="0.10"):
    L, rho, eta = map(q, (L, rho, eta))
    if L <= 0 or rho <= 0 or not (0 <= eta <= 1):
        raise ValueError("require L>0, rho>0, and 0<=eta<=1")
    b = rho * L
    c = eta * L
    s = L + b - c
    if s <= 0:
        raise ValueError("calculated SELL must be positive")
    return b, s, c, L + b + s


def sized_for_retention(L, r="0.95", rho="0.20"):
    L, r, rho = map(q, (L, r, rho))
    if L <= 0 or rho <= 0 or not (0 < r <= 1):
        raise ValueError("require L>0, rho>0, and 0<r<=1")
    b = rho * L
    c = (1 - r) * L
    s = (rho + r) * L
    return b, s, c, L + b + s


def pnl_pullback(L, c, A, K, x):
    L, c, A, K, x = map(q, (L, c, A, K, x))
    if L <= 0 or A <= 0 or K <= 0 or not (0 <= x < A):
        raise ValueError("invalid pullback domain")
    return K * (L * A - c * x)


def pnl_continuation(L, c, A, K, y):
    L, c, A, K, y = map(q, (L, c, A, K, y))
    if L <= 0 or A <= 0 or K <= 0 or y < 0:
        raise ValueError("invalid continuation domain")
    return K * (L * A + c * y)


def verify():
    checks = 0
    rho = F(1, 5)

    # Exact fixed-c table; catches the previously incorrect L=1.20 row.
    expected = [
        (F(1), F(1, 5), F(11, 10), F(23, 10)),
        (F(6, 5), F(6, 25), F(67, 50), F(139, 50)),
        (F(3, 2), F(3, 10), F(17, 10), F(7, 2)),
        (F(2), F(2, 5), F(23, 10), F(47, 10)),
        (F(5, 2), F(1, 2), F(29, 10), F(59, 10)),
        (F(3), F(3, 5), F(7, 2), F(71, 10)),
    ]
    for L, b_exp, s_exp, v_exp in expected:
        b, s, c, v = sized_lots(L, rho, F(1, 10) / L)
        assert (b, s, c, v) == (b_exp, s_exp, F(1, 10), v_exp)
        checks += 1

    # Exact retention table and identities.
    for L in map(F, (1,)):
        pass
    for L in (F(1), F(3, 2), F(2), F(5, 2), F(3)):
        for r in (F(9, 10), F(19, 20), F(99, 100)):
            b, s, c, v = sized_for_retention(L, r, rho)
            assert b == rho * L
            assert s == (rho + r) * L
            assert c == (1 - r) * L
            assert v == (1 + 2 * rho + r) * L
            assert L + b - s == c
            checks += 5

    # Four paths: UP/DOWN are algebraic mirrors; test every sampled point.
    A, K = F(7, 3), F(5, 2)
    for L in (F(1), F(6, 5), F(2), F(3)):
        for eta in (F(0), F(1, 20), F(1, 10), F(1, 2), F(1)):
            b, s, c, v = sized_lots(L, rho, eta)
            assert c == eta * L
            assert v == (1 + 2 * rho - eta) * L
            checks += 2
            for t in (F(0), F(1, 4), F(1, 2), F(3, 4), F(99, 100)):
                x = t * A
                got = pnl_pullback(L, c, A, K, x)
                direct = K * (L * (A - x) + (s - b) * x)
                assert got == direct and got > 0
                checks += 2
            for h in (F(0), F(1, 4), F(1), F(3), F(10)):
                y = h * A
                got = pnl_continuation(L, c, A, K, y)
                direct = K * (L * A + (L + b - s) * y)
                assert got == direct
                if eta > 0:
                    assert got >= K * L * A
                checks += 2

    # Sign boundaries and BE counterexamples.
    L, A, K = F(2), F(3), F(1)
    assert pnl_pullback(L, L, A, K, F(299, 100)) > 0
    assert pnl_pullback(L, L, A, K, F(299, 100)) == F(1, 50)
    assert pnl_pullback(L, F(21, 10), A, K, F(29, 10)) < 0
    assert pnl_continuation(L, F(-1, 10), A, K, F(60)) == 0
    checks += 4

    # Original ratio r=.70; 95% retention; correction of L=1.20 row.
    b, s, c, v = sized_for_retention(F(1), F(7, 10), rho)
    assert (b, s, c, v) == (F(1, 5), F(9, 10), F(3, 10), F(21, 10))
    b, s, c, v = sized_for_retention(F(2), F(19, 20), rho)
    assert (b, s, c, v) == (F(2, 5), F(23, 10), F(1, 10), F(47, 10))
    checks += 2
    return checks


if __name__ == "__main__":
    print(f"PLAN-046 exact Fraction checks: {verify()} checks; PASS")
