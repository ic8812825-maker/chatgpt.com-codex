#!/usr/bin/env python3
"""PLAN-048 exact Fraction Pareto frontier for SELL/Gross/Gross-Net caps."""
from fractions import Fraction as F


def frac(value):
    return value if isinstance(value, F) else F(str(value))


def floor_fraction(value):
    value = frac(value)
    return value.numerator // value.denominator


def ceil_fraction(value):
    value = frac(value)
    return -((-value.numerator) // value.denominator)


def candidates(q, p):
    """Return one minimum-SELL threshold vector for each feasible integer n."""
    q, p = frac(q), frac(p)
    if q <= 0:
        raise ValueError("q must be positive")
    if not 0 < p < 1:
        raise ValueError("p must be between zero and one")
    n_min, n_max = ceil_fraction(1 / q), floor_fraction(5 / q)
    rows = []
    for n in range(n_min, n_max + 1):
        j = (2 * n + 5) // 10  # nearest 0.20*n, half-up
        d = ceil_fraction(p * n)
        net_units = n - d
        if net_units <= 0:
            continue
        sell_units = j + d
        gross_units = n + j + sell_units
        rows.append({
            "n": n,
            "j": j,
            "d": d,
            "k_min": sell_units,
            "L": n * q,
            "b": j * q,
            "s": sell_units * q,
            "V": gross_units * q,
            "c": net_units * q,
            "R": F(gross_units, net_units),
        })
    return rows


def dominates(a, b):
    """True when a is no worse in all three caps and strictly better in one."""
    no_worse = a["s"] <= b["s"] and a["V"] <= b["V"] and a["R"] <= b["R"]
    strictly_better = a["s"] < b["s"] or a["V"] < b["V"] or a["R"] < b["R"]
    return no_worse and strictly_better


def pareto_front(q, p):
    rows = candidates(q, p)
    return [row for row in rows if not any(
        other is not row and dominates(other, row) for other in rows
    )]


def feasible(q, p, S_max, V_max, R_max):
    """Return all n whose single minimum-SELL vector passes all three caps."""
    S_max, V_max, R_max = map(frac, (S_max, V_max, R_max))
    if min(S_max, V_max, R_max) < 0:
        raise ValueError("caps must be non-negative")
    return [
        row for row in candidates(q, p)
        if row["s"] <= S_max and row["V"] <= V_max and row["R"] <= R_max
    ]


def front_signature(q, p):
    return [
        (r["n"], r["L"], r["b"], r["s"], r["V"], r["c"], r["R"])
        for r in pareto_front(q, p)
    ]


def verify():
    checks = 0

    expected = {
        ("0.03", "0.95"): [(34, "1.20", "2.43", "0.03", "81"),
                           (40, "1.38", "2.82", "0.06", "47")],
        ("0.03", "0.96"): [(34, "1.20", "2.43", "0.03", "81"),
                           (50, "1.74", "3.54", "0.06", "59")],
        ("0.03", "0.97"): [(34, "1.20", "2.43", "0.03", "81"),
                           (67, "2.34", "4.74", "0.06", "79")],
        ("0.03", "0.98"): [(50, "1.77", "3.57", "0.03", "119")],
        ("0.03", "0.99"): [(100, "3.57", "7.17", "0.03", "239")],
        ("0.05", "0.95"): [(20, "1.15", "2.35", "0.05", "47")],
        ("0.05", "0.96"): [(25, "1.45", "2.95", "0.05", "59")],
        ("0.05", "0.97"): [(34, "2.00", "4.05", "0.05", "81"),
                           (67, "3.90", "7.90", "0.10", "79")],
        ("0.05", "0.98"): [(50, "2.95", "5.95", "0.05", "119")],
        ("0.05", "0.99"): [(100, "5.95", "11.95", "0.05", "239")],
    }
    for key, wanted in expected.items():
        front = pareto_front(*key)
        actual = [(r["n"], r["s"], r["V"], r["c"], r["R"]) for r in front]
        normalized = [(n, F(s), F(v), F(net), F(ratio))
                      for n, s, v, net, ratio in wanted]
        assert actual == normalized, (key, actual, normalized)
        checks += len(wanted)

    # The independent minima do not form one feasible combination.
    assert not feasible("0.03", "0.95", "1.20", "2.43", "47")
    assert feasible("0.03", "0.95", "1.20", "2.43", "81")[0]["n"] == 34
    assert feasible("0.03", "0.95", "1.38", "2.82", "47")[0]["n"] == 40
    checks += 3

    # A dominated point never passes caps when its dominator fails.
    for q, p in (("0.03", "0.95"), ("0.03", "0.97"),
                 ("0.05", "0.97"), ("0.05", "0.99")):
        rows, front = candidates(q, p), pareto_front(q, p)
        for row in rows:
            if row not in front:
                assert any(dominates(point, row) for point in front)
            checks += 1

    # Feasibility is monotone when any cap is relaxed.
    base = feasible("0.03", "0.95", "1.38", "2.82", "47")
    relaxed = feasible("0.03", "0.95", "1.40", "2.90", "50")
    assert base and len(relaxed) >= len(base)
    checks += 1

    # Minimum SELL is the best k for all three threshold coordinates.
    for row in candidates("0.03", "0.95"):
        n, j, k = row["n"], row["j"], row["k_min"]
        net = n + j - k
        gross = n + j + k
        if net > 1:
            next_ratio = F(gross + 1, net - 1)
            assert next_ratio > row["R"]
        checks += 1
    return checks


if __name__ == "__main__":
    print(f"PLAN-048 exact Fraction checks: {verify()} checks; PASS")
