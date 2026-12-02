#!/usr/bin/env python3
"""PLAN-015 exact-arithmetic regression for the current open-three-leg ledger.

The initially closed losing leg is intentionally excluded. No broker model.
"""
from decimal import Decimal as D


def up_reversal(A, B, K):
    # Original BUY 1.00; new BUY 0.20; new SELL 0.90
    legs = (K*(A-B), -D("0.20")*K*B, D("0.90")*K*B)
    return legs + (sum(legs),)


def up_continuation(A, H, K):
    # Original BUY 1.00; new BUY 0.20; new SELL 0.90
    legs = (K*(A+H), D("0.20")*K*H, -D("0.90")*K*H)
    return legs + (sum(legs),)


def down_reversal(A, B, K):
    # Original SELL 1.00; new SELL 0.20; new BUY 0.90
    legs = (K*(A-B), -D("0.20")*K*B, D("0.90")*K*B)
    return legs + (sum(legs),)


def down_continuation(A, H, K):
    # Original SELL 1.00; new SELL 0.20; new BUY 0.90
    legs = (K*(A+H), D("0.20")*K*H, -D("0.90")*K*H)
    return legs + (sum(legs),)


def main():
    grids = [
        (D("500"), D("1")),
        (D("125.5"), D("2.4")),
        (D("0.25"), D("0.01")),
        (D("700"), D("0.75")),
    ]
    checks = 0
    for A, K in grids:
        for i in range(101):
            B = A * D(i) / D(100)
            expected = K * (A - D("0.30")*B)
            assert up_reversal(A, B, K)[3] == expected
            assert down_reversal(A, B, K)[3] == expected
            checks += 2
            H = A * D(i) / D(10)
            expected_cont = K * (A + D("0.30")*H)
            assert up_continuation(A, H, K)[3] == expected_cont
            assert down_continuation(A, H, K)[3] == expected_cont
            checks += 2
        assert up_reversal(A, A, K) == (
            D(0), -D("0.20")*K*A, D("0.90")*K*A, D("0.70")*K*A)
        assert down_reversal(A, A, K) == (
            D(0), -D("0.20")*K*A, D("0.90")*K*A, D("0.70")*K*A)
        assert up_continuation(A, D(0), K)[3] == K*A
        assert down_continuation(A, D(0), K)[3] == K*A

    print(f"PLAN-015 PASS: {checks} exact Decimal path checks; closed loss excluded; BE not solved.")


if __name__ == "__main__":
    main()
