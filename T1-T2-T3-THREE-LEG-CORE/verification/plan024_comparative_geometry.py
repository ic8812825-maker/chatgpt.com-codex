#!/usr/bin/env python3
"""PLAN-024: Decimal checks for pairwise geometry of the four approved paths.

Only the three open T2 legs are represented by normalized P/L/N equations.
The initially closed losing position is excluded. No trading/execution model.
"""
from decimal import Decimal, getcontext
getcontext().prec = 40
D = Decimal
TOL = D("1e-35")


def close(a, b):
    return abs(a - b) <= TOL


def ret(t):
    t = D(t)
    if not D(0) <= t <= D(1):
        raise ValueError("t must be in [0, 1]")
    p, loss = D(1) - D("0.1") * t, D("0.2") * t
    return p, loss, p - loss


def cont(h):
    h = D(h)
    if h < 0:
        raise ValueError("h must be non-negative")
    p, loss = D(1) + D("1.2") * h, D("0.9") * h
    return p, loss, p - loss


def verify_equal_distance():
    checks = 0
    for x in map(D, ("0", "0.0001", "0.01", "0.1", "0.25", "0.5", "0.75", "1")):
        pr, lr, nr = ret(x)
        pc, lc, nc = cont(x)
        assert pc - pr == D("1.3") * x
        assert lc - lr == D("0.7") * x
        assert nc - nr == D("0.6") * x
        assert (pc, lc, nc) == (pr, lr, nr) if x == 0 else pc > pr and lc > lr and nc > nr
        checks += 3
    return checks


def verify_equal_loss():
    checks = 0
    for ell in map(D, ("0", "0.0001", "0.01", "0.025", "0.05", "0.1", "0.15", "0.2")):
        t, h = D(5) * ell, D(10) * ell / D(9)
        pr, lr, nr = ret(t)
        pc, lc, nc = cont(h)
        assert close(lr, ell) and close(lc, ell)
        assert close(pc - pr, D(11) * ell / D(6))
        assert close(nc - nr, D(11) * ell / D(6))
        checks += 3
    return checks


def verify_only_t2_intersections():
    checks = 0
    # Equal P: p_ret in [0.9,1], p_cont in [1,infinity); equality forces t=h=0.
    # Equal N: n_ret in [0.7,1], n_cont in [1,infinity); same conclusion.
    for t in map(D, ("0", "0.1", "0.25", "0.5", "0.75", "1")):
        for h in map(D, ("0", "0.01", "0.1", "0.5", "1", "10")):
            pr, lr, nr = ret(t)
            pc, lc, nc = cont(h)
            if pr == pc:
                assert t == h == 0
            if nr == nc:
                assert t == h == 0
            if (pr, lr) == (pc, lc):
                assert t == h == 0
            if (lr, nr) == (lc, nc):
                assert t == h == 0
            checks += 4
    assert ret(0) == cont(0) == (D(1), D(0), D(1))
    return checks + 1


def verify_equal_loss_closed_form():
    checks = 0
    # Reconstruct the PLAN-022 identity for every shared loss in [0, 0.2].
    for ell in map(D, ("0", "0.02", "0.04", "0.08", "0.12", "0.16", "0.2")):
        t, h = D(5) * ell, D(10) * ell / D(9)
        pr, lr, nr = ret(t)
        pc, lc, nc = cont(h)
        assert close(pc - pr, D(11) * ell / D(6))
        assert close(nc - nr, D(11) * ell / D(6))
        checks += 1
    return checks


def run_all():
    return (verify_equal_distance() + verify_equal_loss()
            + verify_only_t2_intersections() + verify_equal_loss_closed_form())


if __name__ == "__main__":
    print(f"PLAN-024 normalized Decimal checks: {run_all()}; PASS")
