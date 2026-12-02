#!/usr/bin/env python3
"""PLAN-016 invariant checks for PLAN-015 open-three-leg ledger."""
from decimal import Decimal as D


def reversal(A, B, K):
    assert D(0) <= B <= A
    return K * (A - D("0.30") * B)


def continuation(A, H, K):
    assert H >= 0
    return K * (A + D("0.30") * H)


def main():
    cases = [
        (D("500"), D("1")),
        (D("125.5"), D("2.4")),
        (D("0.25"), D("0.01")),
        (D("700"), D("0.75")),
        (D("10000.125"), D("0.003")),
    ]
    checks = 0
    for A, K in cases:
        prior = reversal(A, D(0), K)
        for i in range(1001):
            B = A * D(i) / D(1000)
            value = reversal(A, B, K)
            assert value >= D("0.70") * K * A
            assert value <= prior
            prior = value
            checks += 2
        assert reversal(A, A, K) == D("0.70") * K * A
        for i in range(1001):
            H = A * D(i) / D(100)
            value = continuation(A, H, K)
            assert value >= K * A
            checks += 1
        assert continuation(A, D(0), K) == K * A

    print(f"PLAN-016 PASS: {checks} exact Decimal invariant checks; idealized open-book only.")


if __name__ == "__main__":
    main()
