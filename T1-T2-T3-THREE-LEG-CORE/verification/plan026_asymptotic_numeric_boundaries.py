#!/usr/bin/env python3
"""PLAN-026 asymptotic and numeric-boundary checks; OPEN ledger only."""
from decimal import Decimal as D, localcontext
from verification.plan025_parameter_sensitivity import (
    return_legs, continuation_legs, aggregates, normalized_return,
    normalized_continuation,
)


def ratios(legs):
    p, loss, net = aggregates(legs)
    return loss/p, loss/net


def verify_extreme_decimal_scales():
    checks = 0
    with localcontext() as ctx:
        ctx.prec = 70
        ctx.Emax = 999999
        ctx.Emin = -999999
        for A, K, x in ((D("1e-200"), D("1e-200"), D("0.25")),
                        (D("1e200"), D("1e200"), D("0.25"))):
            legs = return_legs(A, K, A*x)
            p, loss, net = aggregates(legs)
            assert tuple(v/(K*A) for v in legs) == (1-x, -D("0.20")*x, D("0.90")*x)
            assert (p/(K*A), loss/(K*A), net/(K*A)) == normalized_return(x)
            checks += 2
            h = D("0.5")
            legs = continuation_legs(A, K, A*h)
            p, loss, net = aggregates(legs)
            assert tuple(v/(K*A) for v in legs) == (1+h, D("0.20")*h, -D("0.90")*h)
            assert (p/(K*A), loss/(K*A), net/(K*A)) == normalized_continuation(h)
            checks += 2
    return checks


def verify_a_to_zero_fixed_h():
    checks = 0
    with localcontext() as ctx:
        ctx.prec = 70
        K, H = D(1), D(2)
        previous_r = previous_q = None
        for A in (D(1), D("0.1"), D("0.001"), D("1e-12")):
            legs = continuation_legs(A, K, H)
            r, q = ratios(legs)
            assert r < D("0.75") and q < D(3)
            if previous_r is not None:
                assert r > previous_r and q > previous_q
                checks += 2
            previous_r, previous_q = r, q
        assert abs(D("0.75")-previous_r) < D("1e-10")
        assert abs(D(3)-previous_q) < D("1e-10")
        checks += 2
    return checks


def verify_a_to_infinity_fixed_distances():
    checks = 0
    with localcontext() as ctx:
        ctx.prec = 70
        K, B, H = D(1), D(2), D(2)
        previous = None
        for A in (D(10), D(1000), D("1e9"), D("1e30")):
            r_return = ratios(return_legs(A, K, B))
            r_cont = ratios(continuation_legs(A, K, H))
            current = r_return + r_cont
            if previous is not None:
                assert all(now < before for now, before in zip(current, previous))
                checks += 4
            previous = current
        assert all(x < D("1e-25") for x in previous)
        checks += 4
    return checks


def verify_k_limits():
    checks = 0
    with localcontext() as ctx:
        ctx.prec = 70
        A, H = D(100), D(50)
        base = ratios(continuation_legs(A, D(1), H))
        for K in (D("1e-200"), D("1e200")):
            legs = continuation_legs(A, K, H)
            assert ratios(legs) == base
            p, loss, net = aggregates(legs)
            assert p > 0 and loss > 0 and net > 0
            checks += 2
    for fn, args in ((return_legs, (100, 0, 0)), (continuation_legs, (100, 0, 0))):
        try:
            fn(*args)
        except ValueError:
            checks += 1
        else:
            raise AssertionError("K=0 must be rejected")
    return checks


def verify_fixed_b_domain():
    checks = 0
    for A in (D("1e-12"), D("0.1"), D(1)):
        try:
            return_legs(A, 1, D(1))
        except ValueError:
            if A < 1:
                checks += 1
            else:
                raise
        else:
            assert A >= 1
            checks += 1
    return checks


def verify_all():
    return {
        "extreme_decimal_scales": verify_extreme_decimal_scales(),
        "a_to_zero_fixed_h": verify_a_to_zero_fixed_h(),
        "a_to_infinity_fixed_distances": verify_a_to_infinity_fixed_distances(),
        "k_limits": verify_k_limits(),
        "fixed_b_domain": verify_fixed_b_domain(),
    }


if __name__ == "__main__":
    result = verify_all()
    print("PLAN-026 Decimal boundary checks: " + repr(result) + "; PASS")
