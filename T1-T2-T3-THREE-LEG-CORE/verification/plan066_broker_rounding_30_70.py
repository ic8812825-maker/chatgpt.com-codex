#!/usr/bin/env python3
"""Exact broker-step rounding audit for PLAN-066; research only."""
from fractions import Fraction


def nearest_small_lot_cents(main_cents: int) -> int:
    if main_cents <= 0:
        raise ValueError("main_cents must be positive")
    # Round 0.4 * main_cents to the nearest integer cent.
    # This grid has no half-cent ties.
    return (4 * main_cents + 5) // 10


def audit_row(main_cents: int):
    if not 100 <= main_cents <= 500:
        raise ValueError("main_cents must be in [100, 500]")
    small_cents = nearest_small_lot_cents(main_cents)
    L = Fraction(main_cents, 100)
    m = Fraction(small_cents, 100)
    ret = L - m
    cont = L + m
    ret_share = ret / (ret + cont)
    cont_share = cont / (ret + cont)
    return {
        "main": L,
        "small": m,
        "gross_volume": 2 * L + m,
        "return_pnl_over_KA": ret,
        "continuation_pnl_over_KA": cont,
        "return_share": ret_share,
        "continuation_share": cont_share,
        "small_rounding_error": m - Fraction(2, 5) * L,
    }


def verify():
    rows = [audit_row(n) for n in range(100, 501)]
    assert len(rows) == 401
    exact = [r for r in rows if r["return_share"] == Fraction(3, 10)]
    assert len(exact) == 81
    assert all(r["continuation_share"] == 1 - r["return_share"] for r in rows)
    assert all(r["return_pnl_over_KA"] > 0 for r in rows)
    assert all(r["continuation_pnl_over_KA"] > 0 for r in rows)
    assert all(r["gross_volume"] == 2 * r["main"] + r["small"] for r in rows)
    assert all(abs(r["small_rounding_error"]) <= Fraction(4, 1000) for r in rows)

    worst = max(rows, key=lambda r: abs(r["return_share"] - Fraction(3, 10)))
    assert worst["main"] == Fraction(101, 100)
    assert worst["small"] == Fraction(2, 5)
    assert worst["return_share"] == Fraction(61, 202)
    assert worst["return_share"] - Fraction(3, 10) == Fraction(1, 505)

    # Symmetric lower-side extreme and exact 30/70 lattice.
    lower = audit_row(104)
    assert lower["small"] == Fraction(42, 100)
    assert Fraction(3, 10) - lower["return_share"] == Fraction(1, 520)

    for n, row in zip(range(100, 501), rows):
        assert row["main"] == Fraction(n, 100)
        assert nearest_small_lot_cents(n) == (4 * n + 5) // 10
    return len(rows)


if __name__ == "__main__":
    print(f"PLAN-066 exact audited rows: {verify()}")
