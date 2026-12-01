#!/usr/bin/env python3
"""PLAN-008 algebraic regression checks; idealized only, no broker execution."""
from math import isclose

K = 12.5
A = 37.0
B = 53.0

def ledger(s: int, x: float):
    assert s in (-1, 1)
    realized_closed = -K * A
    floating_kept = K * (A + s * x)
    floating_new = -0.70 * K * s * x
    total = realized_closed + floating_kept + floating_new
    return realized_closed, floating_kept, floating_new, total

checks = 0
for s in (-1, 1):
    # T2: the realized loss and retained floating gain cancel exactly.
    r, f, n, total = ledger(s, 0.0)
    assert isclose(r, -K*A) and isclose(f, K*A)
    assert isclose(n, 0.0) and isclose(total, 0.0)
    checks += 1
    # Movement in the same direction as T1->T2 is profitable gross.
    for h in (0.01, 1.0, B):
        *_, total = ledger(s, s*h)
        assert isclose(total, 0.30*K*h)
        checks += 1
    # Movement opposite to T1->T2 is loss-making gross.
    for h in (0.01, 1.0, B):
        *_, total = ledger(s, -s*h)
        assert isclose(total, -0.30*K*h)
        checks += 1
    # Explicit T3 endpoint: P3=P2-B, included, no post-T3 samples.
    *_, at_t3 = ledger(s, -B)
    assert isclose(at_t3, -0.30*K*s*B)
    checks += 1
    # Mirrored signed exposure is always 0.30*s.
    q_keep = s
    q_new = -0.70*s
    assert isclose(q_keep + q_new, 0.30*s)
    checks += 1

# A and B are independent: changing A must cancel from the post-T2 total.
for a in (0.5, 3.0, 37.0, 1000.0):
    old = A
    A = a
    *_, total = ledger(1, -B)
    assert isclose(total, -0.30*K*B)
    A = old
    checks += 1

print("PASS: PLAN-008 mirrored three-leg full gross PnL")
print(f"Checks: {checks}")
print("Verified: both T1->T2 directions, T2 ledger, both post-T2 slopes, T3 endpoint")
print("Excluded: post-T3, broker fills/costs/margin, live trading")
