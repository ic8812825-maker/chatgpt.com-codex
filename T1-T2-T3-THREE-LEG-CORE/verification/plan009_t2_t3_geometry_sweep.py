#!/usr/bin/env python3
"""PLAN-009: grid check of the idealized T2->T3 gross ledger."""
from math import isclose

A_VALUES = (0.01, 0.5, 1.0, 37.0, 1000.0)
B_VALUES = (0.01, 0.1, 0.5, 1.0, 10.0, 53.0, 1000.0)
K_VALUES = (0.01, 1.0, 12.5, 1000.0)
S_VALUES = (-1, 1)
SAMPLES = 1001


def leg_ledger(s, a, b, k, z):
    x = -b * z
    realized_closed = -k * a
    floating_retained = k * (a + s * x)
    floating_new_020 = 0.20 * k * s * x
    floating_new_090 = -0.90 * k * s * x
    total = realized_closed + floating_retained + floating_new_020 + floating_new_090
    return realized_closed, floating_retained, floating_new_020, floating_new_090, total


checks = 0
scenarios = 0
for s in S_VALUES:
    for a in A_VALUES:
        for b in B_VALUES:
            for k in K_VALUES:
                scenarios += 1
                previous = None
                for i in range(SAMPLES):
                    z = i / (SAMPLES - 1)
                    r, keep, n020, n090, actual = leg_ledger(s, a, b, k, z)
                    expected = -0.30 * k * s * b * z
                    assert isclose(actual, expected, rel_tol=1e-10, abs_tol=1e-9)
                    assert isclose(n020 + n090, -0.70 * k * s * x, rel_tol=1e-12, abs_tol=1e-9)
                    checks += 2
                    if previous is not None:
                        if s == 1:
                            assert actual <= previous + 1e-9
                        else:
                            assert actual >= previous - 1e-9
                        checks += 1
                    previous = actual
                assert isclose(leg_ledger(s, a, b, k, 0.0)[-1], 0.0, abs_tol=1e-9)
                assert isclose(previous, -0.30 * k * s * b, rel_tol=1e-10, abs_tol=1e-9)
                checks += 2
                if s == 1 and b >= a:
                    z_t1 = a / b
                    at_t1 = leg_ledger(s, a, b, k, z_t1)[-1]
                    assert isclose(at_t1, -0.30 * k * a, rel_tol=1e-10, abs_tol=1e-9)
                    checks += 1

print("PASS: PLAN-009 T2-to-T3 continuous geometry")
print(f"Scenarios: {scenarios}; samples per scenario: {SAMPLES}")
print(f"Assertions: {checks}")
print("A and B independent; both s branches; T2 and T3 included")
print("Gross-only idealized model; no broker costs, margin, or live trading")
