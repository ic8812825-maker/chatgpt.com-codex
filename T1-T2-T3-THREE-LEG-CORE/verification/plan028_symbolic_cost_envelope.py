#!/usr/bin/env python3
"""PLAN-028 symbolic cost headroom checks; four scenarios, OPEN ledger only."""
from decimal import Decimal as D, localcontext


def finite(x, name):
    try:
        v = D(str(x))
    except Exception as exc:
        raise ValueError(f"{name} must be Decimal-compatible") from exc
    if not v.is_finite():
        raise ValueError(f"{name} must be finite")
    return v


def positive(x, name):
    v = finite(x, name)
    if v <= 0:
        raise ValueError(f"{name} must be positive")
    return v


def return_net(A, K, B, C):
    A, K = positive(A, "A"), positive(K, "K")
    B, C = finite(B, "B"), finite(C, "C")
    if B < 0 or B > A or C < 0:
        raise ValueError("require 0<=B<=A and C>=0")
    gross = K*(A-D("0.30")*B)
    return gross, gross-C


def continuation_net(A, K, H, C):
    A, K = positive(A, "A"), positive(K, "K")
    H, C = finite(H, "H"), finite(C, "C")
    if H < 0 or C < 0:
        raise ValueError("require H>=0 and C>=0")
    gross = K*(A+D("0.30")*H)
    return gross, gross-C


def verify_return_cost_thresholds():
    checks = 0
    A, K = D(100), D(2)
    for t in (D(0), D("0.1"), D("0.5"), D("0.9"), D(1)):
        B = A*t
        threshold = K*A*(1-D("0.30")*t)
        for C, expected_sign in ((threshold-D("0.01"), 1),
                                 (threshold, 0),
                                 (threshold+D("0.01"), -1)):
            gross, net = return_net(A, K, B, C)
            assert gross == threshold
            assert (net > 0)-(net < 0) == expected_sign
            checks += 1
    return checks


def verify_continuation_cost_thresholds():
    checks = 0
    A, K = D(100), D("0.5")
    for h in (D(0), D("0.01"), D(1), D(10), D("1e6")):
        H = A*h
        threshold = K*A*(1+D("0.30")*h)
        for C, expected_sign in ((threshold-D("0.01"), 1),
                                 (threshold, 0),
                                 (threshold+D("0.01"), -1)):
            gross, net = continuation_net(A, K, H, C)
            assert gross == threshold
            assert (net > 0)-(net < 0) == expected_sign
            checks += 1
    return checks


def verify_return_global_floor():
    checks = 0
    A, K = D(100), D(2)
    floor = D("0.70")*K*A
    for t in (D(0), D("0.25"), D("0.5"), D("0.75"), D(1)):
        B = A*t
        for C in (floor-D("0.01"), floor, floor+D("0.01")):
            _, net = return_net(A, K, B, C)
            if C <= floor:
                assert net >= 0
            else:
                assert net < 0 if t == 1 else net > 0
            checks += 1
    return checks


def verify_invalid_costs_and_domains():
    checks = 0
    for args in ((100, 1, -1, 0), (100, 1, 101, 0), (100, 1, 0, -1)):
        try:
            return_net(*args)
        except ValueError:
            checks += 1
        else:
            raise AssertionError("invalid return inputs accepted")
    for args in ((100, 1, -1, 0), (100, 1, 0, -1)):
        try:
            continuation_net(*args)
        except ValueError:
            checks += 1
        else:
            raise AssertionError("invalid continuation inputs accepted")
    for args in ((100, 1, "NaN", 0), (100, 1, 0, "Infinity")):
        try:
            return_net(*args)
        except ValueError:
            checks += 1
        else:
            raise AssertionError("non-finite return inputs accepted")
    return checks


def verify_all():
    return {
        "return_thresholds": verify_return_cost_thresholds(),
        "continuation_thresholds": verify_continuation_cost_thresholds(),
        "return_global_floor": verify_return_global_floor(),
        "invalid_inputs": verify_invalid_costs_and_domains(),
    }


if __name__ == "__main__":
    print("PLAN-028 symbolic cost checks: " + repr(verify_all()) + "; PASS")
