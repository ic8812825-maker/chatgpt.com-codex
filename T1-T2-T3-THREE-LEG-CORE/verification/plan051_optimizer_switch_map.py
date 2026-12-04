#!/usr/bin/env python3
"""PLAN-051 exact rational parameter cells and global optimizer map."""
from fractions import Fraction as F


def frac(value):
    return value if isinstance(value, F) else F(str(value))


def floor_fraction(value):
    value = frac(value)
    return value.numerator // value.denominator


def ceil_fraction(value):
    value = frac(value)
    return -((-value.numerator) // value.denominator)


def buy_units(n):
    if n < 1:
        raise ValueError("n must be positive")
    return (2 * n + 5) // 10


def parameter_cells(q_min, q_max, p_min, p_max, S_max, V_max, R_max):
    """Enumerate all nonempty exact (n,d) rectangles in a closed q/p domain."""
    q_min, q_max, p_min, p_max, S_max, V_max, R_max = map(
        frac, (q_min, q_max, p_min, p_max, S_max, V_max, R_max)
    )
    if not 0 < q_min <= q_max:
        raise ValueError("require 0 < q_min <= q_max")
    if not 0 < p_min <= p_max < 1:
        raise ValueError("require 0 < p_min <= p_max < 1")
    if S_max < 0 or V_max < 0 or R_max <= 0:
        raise ValueError("invalid caps")

    n_min = ceil_fraction(1 / q_max)
    n_max = floor_fraction(5 / q_min)
    cells = []

    for n in range(n_min, n_max + 1):
        j = buy_units(n)
        q_lo = max(q_min, F(1, n))
        q_domain_hi = min(q_max, F(5, n))
        if q_lo > q_domain_hi:
            continue

        for d in range(1, n):
            p_cell_lo, p_cell_hi = F(d - 1, n), F(d, n)
            p_lo = max(p_min, p_cell_lo)
            p_hi = min(p_max, p_cell_hi)
            # The p-cell is open on its left and closed on its right.
            p_lo_inclusive = p_lo > p_cell_lo
            if p_lo > p_hi or (p_lo == p_hi and not p_lo_inclusive):
                continue

            gross_units = n + 2 * j + d
            net_units = n - d
            ratio = F(gross_units, net_units)
            if ratio > R_max:
                continue

            q_hi = min(
                q_domain_hi,
                S_max / (j + d),
                V_max / gross_units,
            )
            if q_lo > q_hi:
                continue

            cells.append({
                "n": n,
                "d": d,
                "j": j,
                "q_low": q_lo,
                "q_high": q_hi,
                "p_low": p_lo,
                "p_high": p_hi,
                "p_low_inclusive": p_lo_inclusive,
                "p_high_inclusive": True,
                "gross_coefficient": gross_units,
                "net_coefficient": net_units,
                "gross_net": ratio,
            })
    return cells


def active_at(q, p, cells):
    q, p = frac(q), frac(p)
    return [
        cell for cell in cells
        if cell["q_low"] <= q <= cell["q_high"]
        and (
            (cell["p_low"] < p or
             (cell["p_low_inclusive"] and cell["p_low"] == p))
            and p <= cell["p_high"]
        )
    ]


def optimizer_at(q, p, cells):
    """Return all active cells and all tied global optimizers."""
    active = active_at(q, p, cells)
    if not active:
        return {
            "active": [],
            "gross_min": [],
            "net_max": [],
            "ratio_min": [],
        }

    min_g = min(c["gross_coefficient"] for c in active)
    max_n = max(c["net_coefficient"] for c in active)
    min_h = min(c["gross_net"] for c in active)
    return {
        "active": [(c["n"], c["d"]) for c in active],
        "gross_min": [(c["n"], c["d"]) for c in active
                      if c["gross_coefficient"] == min_g],
        "net_max": [(c["n"], c["d"]) for c in active
                    if c["net_coefficient"] == max_n],
        "ratio_min": [(c["n"], c["d"]) for c in active
                      if c["gross_net"] == min_h],
    }


def critical_boundaries(cells):
    """Return exact event coordinates; open/closed behavior is handled by optimizer_at."""
    return {
        "q": sorted({x for c in cells for x in (c["q_low"], c["q_high"])}),
        "p": sorted({x for c in cells for x in (c["p_low"], c["p_high"])}),
    }


def verify():
    checks = 0
    cells = parameter_cells(
        "0.025", "0.030", "0.90", "0.96",
        "1.38", "2.82", "47",
    )
    assert cells
    checks += 1

    at_upper = optimizer_at("0.03", "0.95", cells)
    assert at_upper["active"] == [(40, 38)]
    assert at_upper["gross_min"] == [(40, 38)]
    assert at_upper["net_max"] == [(40, 38)]
    assert at_upper["ratio_min"] == [(40, 38)]
    checks += 4

    # p=0.95 belongs to d=38; immediately to the right it jumps to d=39,
    # whose Gross/Net=95 exceeds the cap 47.
    assert optimizer_at("0.03", "0.950001", cells)["active"] == []
    checks += 1

    # q=0.03 is included; immediately above, the SELL/Gross caps exclude n=40.
    assert optimizer_at("0.03", "0.95", cells)["active"] == [(40, 38)]
    assert optimizer_at("0.030001", "0.95", cells)["active"] == []
    checks += 2

    # The lower q endpoint is included and preserves the same optimizer.
    at_lower = optimizer_at("0.025", "0.95", cells)
    assert at_lower["active"] == [(40, 38)]
    checks += 1

    # p lower boundary is open: 0.925 is not in d=38 cell, but is in d=37 cell
    # when that cell itself satisfies the caps.
    p_edge_cells = parameter_cells(
        "0.025", "0.030", "0.925", "0.95",
        "1.38", "2.82", "47",
    )
    edge = optimizer_at("0.03", "0.925", p_edge_cells)
    assert (40, 37) in edge["active"]
    assert (40, 38) not in edge["active"]
    checks += 2

    boundaries = critical_boundaries(cells)
    assert boundaries["q"] == sorted(set(boundaries["q"]))
    assert boundaries["p"] == sorted(set(boundaries["p"]))
    checks += 2

    # Tied optimizers are all returned, not silently reduced to one.
    tied = [
        {"n": 10, "d": 1, "q_low": F("0.1"), "q_high": F("0.1"),
         "p_low": F("0.5"), "p_high": F("0.5"), "p_low_inclusive": True,
         "gross_coefficient": 12, "net_coefficient": 9, "gross_net": F(4, 3)},
        {"n": 11, "d": 1, "q_low": F("0.1"), "q_high": F("0.1"),
         "p_low": F("0.5"), "p_high": F("0.5"), "p_low_inclusive": True,
         "gross_coefficient": 12, "net_coefficient": 9, "gross_net": F(4, 3)},
    ]
    tie_result = optimizer_at("0.1", "0.5", tied)
    assert tie_result["gross_min"] == [(10, 1), (11, 1)]
    assert tie_result["net_max"] == [(10, 1), (11, 1)]
    assert tie_result["ratio_min"] == [(10, 1), (11, 1)]
    checks += 3

    return checks


if __name__ == "__main__":
    print(f"PLAN-051 exact Fraction checks: {verify()} checks; PASS")
