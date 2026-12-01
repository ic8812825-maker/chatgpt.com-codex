#!/usr/bin/env python3
"""PLAN-007 algebraic checks for corrected initial lock; research only."""
from math import isclose

def lock_pnl(delta, k=1.0):
    return k*delta, -k*delta  # BUY, SELL opened at same T1 price

def close_loser_keep_winner(delta, k=1.0):
    buy, sell = lock_pnl(delta, k)
    if delta > 0: return sell, buy, "SELL", "BUY"
    if delta < 0: return buy, sell, "BUY", "SELL"
    raise ValueError("T2 must differ from T1")

def main():
    for delta in (100.0, 0.01, -0.01, -100.0):
        realized, floating, closed, kept = close_loser_keep_winner(delta, 2.5)
        assert realized < 0 < floating and isclose(realized+floating, 0.0, abs_tol=1e-12)
        assert (closed, kept) == (("SELL", "BUY") if delta > 0 else ("BUY", "SELL"))
    fixed_pair_signed = 0.20 - 0.90
    mirrored_pair_signed = -0.20 + 0.90
    assert isclose(fixed_pair_signed, -0.70) and isclose(mirrored_pair_signed, 0.70)
    assert isclose(-1.00+fixed_pair_signed, -1.70)
    assert isclose(-1.00+mirrored_pair_signed, -0.30)
    print("PASS: PLAN-007 corrected initial-lock lifecycle")
    print("Checks: T2 above/below T1, realized/floating offset, new-leg orientation fork")
    print("Scope: through T3 inclusive; no post-T3; no live trading")

if __name__ == "__main__": main()
