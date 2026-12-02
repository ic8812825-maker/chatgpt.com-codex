#!/usr/bin/env python3
"""PLAN-027: exact rational oracle and bounded subtraction conditioning."""
from decimal import Decimal as D, localcontext
from fractions import Fraction as F
from itertools import product


def frac(x):
    return F(D(str(x)))


def exact_return(A, K, B):
    A, K, B = map(frac, (A, K, B))
    p = K * (A - F(1, 10)*B)
    loss = K * F(1, 5)*B
    net = K * (A - F(3, 10)*B)
    return p, loss, net


def exact_continuation(A, K, H):
    A, K, H = map(frac, (A, K, H))
    p = K * (A + F(6, 5)*H)
    loss = K * F(9, 10)*H
    net = K * (A + F(3, 10)*H)
    return p, loss, net


def relative_error(got, expected):
    got = F(got)
    if expected == 0:
        return F(0) if got == 0 else None
    return abs(got-expected)/abs(expected)


def decimal_return(A, K, B, precision):
    with localcontext() as ctx:
        ctx.prec = precision
        A, K, B = map(D, (str(A), str(K), str(B)))
        p = K*(A-D("0.10")*B)
        loss = K*D("0.20")*B
        net_direct = K*(A-D("0.30")*B)
        net_sub = p-loss
        return p, loss, net_direct, net_sub


def decimal_continuation(A, K, H, precision):
    with localcontext() as ctx:
        ctx.prec = precision
        A, K, H = map(D, (str(A), str(K), str(H)))
        p = K*(A+D("1.20")*H)
        loss = K*D("0.90")*H
        net_direct = K*(A+D("0.30")*H)
        net_sub = p-loss
        return p, loss, net_direct, net_sub


def verify_condition_bounds():
    checks = 0
    with localcontext() as ctx:
        ctx.prec = 60
        for t in (D(0), D("0.1"), D("0.5"), D("0.9"), D(1)):
            kappa = (1+D("0.10")*t)/(1-D("0.30")*t)
            assert kappa <= D(11)/D(7)
            assert kappa < 7
            checks += 2
        for h in (D(0), D("0.001"), D(1), D(10), D("1e6"), D("1e30")):
            kappa = (1+D("2.10")*h)/(1+D("0.30")*h)
            assert kappa < 7
            checks += 1
        assert D(11)/D(7) < 7
        checks += 1
    return checks


def verify_fraction_oracle_and_decimal():
    checks = 0
    grid = [
        (D("1e-100"), D("1e100"), D("0.25")),
        (D("1e100"), D("1e-100"), D("0.75")),
        (D("123.456789"), D("0.00003125"), D("0.999999")),
        (D("1e30"), D("1e-20"), D("1e30")),
    ]
    for A, K, x in grid:
        B = A*x
        exact = exact_return(A, K, B)
        for precision in (28, 40, 70):
            got = decimal_return(A, K, B, precision)
            for value, expected in zip((got[0], got[1], got[2]), exact):
                err = relative_error(value, expected)
                assert err is not None and err <= F(1, 10**(precision-5))
                checks += 1
            err = relative_error(got[3], exact[2])
            assert err is not None and err <= F(1, 10**(precision-5))
            checks += 1
    for A, K, x in grid:
        H = A*x
        exact = exact_continuation(A, K, H)
        for precision in (28, 40, 70):
            got = decimal_continuation(A, K, H, precision)
            for value, expected in zip((got[0], got[1], got[2]), exact):
                err = relative_error(value, expected)
                assert err is not None and err <= F(1, 10**(precision-5))
                checks += 1
            err = relative_error(got[3], exact[2])
            assert err is not None and err <= F(1, 10**(precision-5))
            checks += 1
    return checks


def verify_subtraction_condition_on_legs():
    checks = 0
    # The two sign orientations have identical P/L/N in the normative mirror pairs.
    for A, K, x in product((D("0.1"), D(1), D(1000)),
                           (D("0.01"), D(1), D(100)),
                           (D(0), D("0.25"), D(1))):
        p, loss, n = exact_return(A, K, A*x)
        assert p-loss == n and (p+loss)/n <= F(11, 7)
        checks += 1
        h = x*D(100)
        p, loss, n = exact_continuation(A, K, h)
        assert p-loss == n and (p+loss)/n < 7
        checks += 1
    return checks


def verify_all():
    return {
        "condition_bounds": verify_condition_bounds(),
        "fraction_oracle_decimal": verify_fraction_oracle_and_decimal(),
        "leg_aggregates": verify_subtraction_condition_on_legs(),
    }


if __name__ == "__main__":
    result = verify_all()
    print("PLAN-027 checks: " + repr(result) + "; PASS")
