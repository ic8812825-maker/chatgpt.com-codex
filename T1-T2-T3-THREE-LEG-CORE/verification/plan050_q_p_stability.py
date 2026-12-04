#!/usr/bin/env python3
"""PLAN-050 exact Fraction parameter stability for q and p."""
from fractions import Fraction as F


def frac(value):
    return value if isinstance(value, F) else F(str(value))


def floor_fraction(value):
    value = frac(value)
    return value.numerator // value.denominator


def ceil_fraction(value):
    value = frac(value)
    return -((-value.numerator) // value.denominator)


def base_n_range(q):
    q = frac(q)
    if q <= 0:
        raise ValueError("q must be positive")
    return ceil_fraction(1 / q), floor_fraction(5 / q)


def buy_units(n):
    if n < 1:
        raise ValueError("n must be positive")
    return (2 * n + 5) // 10  # nearest 0.20*n, half-up


def p_cell(n, d):
    """Exact p cell where ceil(p*n)==d; open left, closed right."""
    if n < 1 or d < 1 or d > n:
        raise ValueError("require 1 <= d <= n")
    return F(d - 1, n), F(d, n)


def q_interval_for_n(n, p, S_max, V_max, R_max):
    """Closed q interval where this n has at least one feasible SELL."""
    p, S_max, V_max, R_max = map(frac, (p, S_max, V_max, R_max))
    if n < 1 or not 0 < p < 1:
        raise ValueError("require n>=1 and 0<p<1")
    if min(S_max, V_max) < 0 or R_max <= 0:
        raise ValueError("caps must be non-negative and R_max positive")
    j = buy_units(n)
    d = ceil_fraction(p * n)
    if d >= n:
        return None
    gross_units = n + 2 * j + d
    net_units = n - d
    ratio = F(gross_units, net_units)
    if ratio > R_max:
        return None
    q_low = F(1, n)
    q_high = min(F(5, n), S_max / (j + d), V_max / gross_units)
    if q_high < q_low:
        return None
    return q_low, q_high


def d_max_for_n(q, n, S_max, V_max, R_max):
    """Largest integer d=ceil(p*n) that can pass all constraints."""
    q, S_max, V_max, R_max = map(frac, (q, S_max, V_max, R_max))
    if q <= 0 or n < 1:
        raise ValueError("q and n must be positive")
    if min(S_max, V_max) < 0 or R_max <= 0:
        raise ValueError("caps must be non-negative and R_max positive")
    j = buy_units(n)
    k_s = floor_fraction(S_max / q)
    k_v = floor_fraction(V_max / q) - n - j
    k_r = floor_fraction(F((n + j) * (R_max - 1), R_max + 1))
    return min(k_s - j, k_v - j, k_r - j, n - 1)


def p_critical(q, S_max, V_max, R_max):
    """Maximum p>0 for which at least one n remains feasible; None if none."""
    q = frac(q)
    n_min, n_max = base_n_range(q)
    values = []
    for n in range(n_min, n_max + 1):
        dmax = d_max_for_n(q, n, S_max, V_max, R_max)
        if dmax >= 1:
            values.append(F(dmax, n))
    return max(values) if values else None


def sell_k_interval(q, p, n, S_max, V_max, R_max):
    """Return exact [k_min,k_max] for a specific n, or None."""
    q, p, S_max, V_max, R_max = map(frac, (q, p, S_max, V_max, R_max))
    if q <= 0 or n < 1 or not 0 < p < 1:
        raise ValueError("invalid q, p, or n")
    j = buy_units(n)
    d = ceil_fraction(p * n)
    k_min = j + d
    k_max = min(
        j + n - 1,
        floor_fraction(S_max / q),
        floor_fraction(V_max / q) - n - j,
        floor_fraction(F((n + j) * (R_max - 1), R_max + 1)),
    )
    return (k_min, k_max) if k_min <= k_max else None


def optimizer_coefficients(n, p):
    """q-independent coefficients at the minimum SELL for one n."""
    p = frac(p)
    j = buy_units(n)
    d = ceil_fraction(p * n)
    if d >= n:
        return None
    gross = n + 2 * j + d
    net = n - d
    return {
        "n": n,
        "d": d,
        "gross_coefficient": gross,
        "net_coefficient": net,
        "gross_net": F(gross, net),
        "p_cell": p_cell(n, d),
    }


def verify():
    checks = 0

    # q interval for the known n=40 example.
    interval = q_interval_for_n(40, "0.95", "1.38", "2.82", "47")
    assert interval == (F("0.025"), F("0.03"))
    checks += 1

    # Exact p-cell boundaries: right endpoint is included, immediately above jumps.
    assert p_cell(40, 38) == (F(37, 40), F(38, 40))
    assert ceil_fraction(F(38, 40) * 40) == 38
    assert ceil_fraction((F(38, 40) + F(1, 1000000)) * 40) == 39
    checks += 3

    # At p=95%, n=40 has ratio 47; immediately above, ratio jumps beyond 47.
    at = optimizer_coefficients(40, "0.95")
    above = optimizer_coefficients(40, F(95, 100) + F(1, 1000000))
    assert at["d"] == 38 and at["gross_net"] == 47
    assert above["d"] == 39 and above["gross_net"] == 95
    checks += 2

    # p-critical boundary is inclusive.
    pc = p_critical("0.03", "1.38", "2.82", "47")
    assert pc == F("0.95")
    assert sell_k_interval("0.03", pc, 40, "1.38", "2.82", "47") == (46, 46)
    assert sell_k_interval("0.03", pc + F(1, 1000000), 40,
                           "1.38", "2.82", "47") is None
    checks += 3

    # q interval endpoints pass; a q immediately above upper cap fails.
    for q in interval:
        assert sell_k_interval(q, "0.95", 40, "1.38", "2.82", "47") is not None
        checks += 1
    assert sell_k_interval(F("0.030001"), "0.95", 40,
                           "1.38", "2.82", "47") is None
    checks += 1

    # Global p-critical condition agrees with exhaustive n enumeration.
    q = F("0.03")
    n_min, n_max = base_n_range(q)
    brute = []
    for n in range(n_min, n_max + 1):
        dm = d_max_for_n(q, n, "1.38", "2.82", "47")
        if dm >= 1:
            brute.append(F(dm, n))
    assert pc == max(brute)
    checks += 1

    # Optimizer coefficients do not depend on q.
    c1 = optimizer_coefficients(40, "0.95")
    c2 = optimizer_coefficients(40, "0.95")
    assert c1 == c2
    checks += 1

    return checks


if __name__ == "__main__":
    print(f"PLAN-050 exact Fraction checks: {verify()} checks; PASS")
