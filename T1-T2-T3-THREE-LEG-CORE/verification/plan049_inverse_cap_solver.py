#!/usr/bin/env python3
"""PLAN-049 exact inverse solver for three simultaneous lot caps."""
from fractions import Fraction as F


def frac(value):
    return value if isinstance(value, F) else F(str(value))


def floor_fraction(value):
    value = frac(value)
    return value.numerator // value.denominator


def ceil_fraction(value):
    value = frac(value)
    return -((-value.numerator) // value.denominator)


def inverse_solve(q, p, S_max, V_max, R_max):
    """Solve all integer n and SELL k intervals under three simultaneous caps."""
    q, p = frac(q), frac(p)
    S_max, V_max, R_max = map(frac, (S_max, V_max, R_max))
    if q <= 0:
        raise ValueError("q must be positive")
    if not 0 < p < 1:
        raise ValueError("p must be between zero and one")
    if S_max < 0 or V_max < 0 or R_max <= 0:
        raise ValueError("caps must be non-negative and R_max positive")

    n_min, n_max = ceil_fraction(1 / q), floor_fraction(5 / q)
    feasible_rows = []
    critical = {"S": set(), "V": set(), "R": set()}

    for n in range(n_min, n_max + 1):
        j = (2 * n + 5) // 10
        d = ceil_fraction(p * n)
        k_min = j + d
        net_min_units = n + j - k_min
        if net_min_units <= 0:
            continue

        gross_min_units = n + j + k_min
        threshold_s = q * k_min
        threshold_v = q * gross_min_units
        threshold_r = F(gross_min_units, net_min_units)
        critical["S"].add(threshold_s)
        critical["V"].add(threshold_v)
        critical["R"].add(threshold_r)

        k_caps = (
            j + n - 1,
            floor_fraction(S_max / q),
            floor_fraction(V_max / q) - n - j,
            floor_fraction(F((n + j) * (R_max - 1), R_max + 1)),
        )
        k_max = min(k_caps)
        if k_min > k_max:
            continue

        net_max_units = n + j - k_max
        gross_max_units = n + j + k_max
        feasible_rows.append({
            "n": n,
            "j": j,
            "d": d,
            "k_min": k_min,
            "k_max": k_max,
            "L": n * q,
            "b": j * q,
            "sell_min": q * k_min,
            "sell_max": q * k_max,
            "gross_min": q * gross_min_units,
            "gross_max": q * gross_max_units,
            "net_min": q * net_max_units,
            "net_max": q * net_min_units,
            "retention_min": F(k_min - j, n),
            "retention_max": F(k_max - j, n),
            "ratio_min": threshold_r,
            "ratio_max": F(gross_max_units, net_max_units),
        })

    if feasible_rows:
        min_gross = min(row["gross_min"] for row in feasible_rows)
        max_net = max(row["net_max"] for row in feasible_rows)
        min_ratio = min(row["ratio_min"] for row in feasible_rows)
        max_retention = max(row["retention_max"] for row in feasible_rows)
        global_min_gross = [r["n"] for r in feasible_rows if r["gross_min"] == min_gross]
        global_max_net = [r["n"] for r in feasible_rows if r["net_max"] == max_net]
        global_min_ratio = [r["n"] for r in feasible_rows if r["ratio_min"] == min_ratio]
        global_max_retention = [
            (r["n"], r["k_max"]) for r in feasible_rows
            if r["retention_max"] == max_retention
        ]
    else:
        min_gross = max_net = min_ratio = max_retention = None
        global_min_gross = global_max_net = global_min_ratio = global_max_retention = []

    return {
        "feasible_by_n": feasible_rows,
        "global_min_gross": {"value": min_gross, "n": global_min_gross},
        "global_max_net": {"value": max_net, "n": global_max_net},
        "global_min_gross_net": {"value": min_ratio, "n": global_min_ratio},
        "global_max_retention": {"value": max_retention, "n_k": global_max_retention},
        "critical_caps": {key: sorted(values) for key, values in critical.items()},
    }


def verify():
    checks = 0

    exact = inverse_solve("0.03", "0.95", "1.38", "2.82", "47")
    assert [r["n"] for r in exact["feasible_by_n"]] == [40]
    row = exact["feasible_by_n"][0]
    assert (row["k_min"], row["k_max"]) == (46, 46)
    assert (row["sell_min"], row["gross_min"], row["net_max"], row["ratio_min"]) == (
        F("1.38"), F("2.82"), F("0.06"), F(47)
    )
    checks += 3

    assert inverse_solve("0.03", "0.95", "1.37", "2.82", "47")["feasible_by_n"] == []
    assert inverse_solve("0.03", "0.95", "1.38", "2.81", "47")["feasible_by_n"] == []
    checks += 2

    loose = inverse_solve("0.03", "0.95", "1.50", "3.00", "100")
    assert loose["feasible_by_n"][0]["n"] == 34
    assert loose["feasible_by_n"][0]["sell_min"] == F("1.20")
    assert loose["feasible_by_n"][0]["gross_min"] == F("2.43")
    assert loose["feasible_by_n"][0]["net_max"] == F("0.03")
    assert loose["feasible_by_n"][0]["ratio_min"] == 81
    checks += 5

    # A wider ratio cap creates a nontrivial SELL interval at n=34.
    interval = inverse_solve("0.03", "0.95", "1.50", "3.00", "200")
    n34 = next(r for r in interval["feasible_by_n"] if r["n"] == 34)
    assert n34["k_min"] == 40 and n34["k_max"] >= 40
    assert n34["sell_min"] <= n34["sell_max"]
    assert n34["gross_min"] <= n34["gross_max"]
    assert n34["net_min"] <= n34["net_max"]
    assert n34["ratio_min"] <= n34["ratio_max"]
    checks += 5

    # Every reported interval endpoint obeys all caps and integer constraints.
    for result in (exact, loose, interval):
        for row in result["feasible_by_n"]:
            assert row["sell_max"] <= F("1.50") or result is exact
            assert row["k_min"] <= row["k_max"]
            assert row["gross_min"] <= row["gross_max"]
            assert row["net_min"] <= row["net_max"]
            checks += 4

    # Critical thresholds are sorted, unique, and contain each feasible entry threshold.
    for key in ("S", "V", "R"):
        values = interval["critical_caps"][key]
        assert values == sorted(set(values))
        checks += 1
    for row in interval["feasible_by_n"]:
        assert row["sell_min"] in interval["critical_caps"]["S"]
        assert row["gross_min"] in interval["critical_caps"]["V"]
        assert row["ratio_min"] in interval["critical_caps"]["R"]
        checks += 3

    return checks


if __name__ == "__main__":
    print(f"PLAN-049 exact Fraction checks: {verify()} checks; PASS")
