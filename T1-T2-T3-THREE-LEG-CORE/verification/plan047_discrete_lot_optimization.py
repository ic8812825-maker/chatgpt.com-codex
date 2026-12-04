#!/usr/bin/env python3
"""PLAN-047 exact Fraction verifier for discretely rounded BUY sizing."""
from fractions import Fraction as F


def frac(value):
    return value if isinstance(value, F) else F(str(value))


def floor_fraction(value):
    value = frac(value)
    return value.numerator // value.denominator


def ceil_fraction(value):
    value = frac(value)
    return -((-value.numerator) // value.denominator)


def round_buy_units_half_up(n):
    """Round n/5 to nearest integer; exact half-up rule."""
    if not isinstance(n, int) or n <= 0:
        raise ValueError("n must be a positive integer")
    return (2 * n + 5) // 10


def mode_b_candidates(q, S_max=None, V_max=None, R_max="47"):
    """Return all feasible n and the complete integer SELL interval per n.

    All inputs are exact rationals. None disables the corresponding lot cap.
    The minimum SELL k_min is sufficient to decide feasibility for each n,
    because larger k worsens SELL, Gross, Net, and Gross/Net simultaneously.
    """
    q = frac(q)
    R_max = frac(R_max)
    S_max = None if S_max is None else frac(S_max)
    V_max = None if V_max is None else frac(V_max)
    if q <= 0:
        raise ValueError("q must be positive")
    if R_max <= 0:
        raise ValueError("R_max must be positive")
    if S_max is not None and S_max < 0:
        raise ValueError("S_max must be non-negative")
    if V_max is not None and V_max < 0:
        raise ValueError("V_max must be non-negative")

    n_min = ceil_fraction(1 / q)
    n_max = floor_fraction(5 / q)
    results = []

    for n in range(n_min, n_max + 1):
        j = round_buy_units_half_up(n)
        d = (19 * n + 19) // 20  # ceil(19*n/20), integer-only
        k_min = j + d

        caps = [j + n - 1]
        if S_max is not None:
            caps.append(floor_fraction(S_max / q))
        if V_max is not None:
            caps.append(floor_fraction(V_max / q) - n - j)
        caps.append(floor_fraction(F((n + j) * (R_max - 1), R_max + 1)))
        k_max = min(caps)

        if k_min <= k_max:
            k = k_min
            net_units = n + j - k
            gross_units = n + j + k
            results.append({
                "n": n,
                "j": j,
                "k_min": k_min,
                "k_max": k_max,
                "L": n * q,
                "b": j * q,
                "s_min": k * q,
                "c": net_units * q,
                "V_min": gross_units * q,
                "retention": F(k - j, n),
                "gross_net": F(gross_units, net_units),
                "sell_choices": k_max - k_min + 1,
            })
    return results


def verify():
    checks = 0

    expected = {
        "0.01": (100, "1.00", "0.20", "1.15", "0.05", "2.35"),
        "0.05": (20, "1.00", "0.20", "1.15", "0.05", "2.35"),
        "0.10": (20, "2.00", "0.40", "2.30", "0.10", "4.70"),
        "0.15": (20, "3.00", "0.60", "3.45", "0.15", "7.05"),
        "0.20": (20, "4.00", "0.80", "4.60", "0.20", "9.40"),
        "0.25": (20, "5.00", "1.00", "5.75", "0.25", "11.75"),
    }
    for q, row in expected.items():
        found = mode_b_candidates(q, R_max="47")
        assert found
        best = found[0]
        assert best["n"] == row[0]
        assert tuple(best[key] for key in ("L", "b", "s_min", "c", "V_min")) == tuple(F(x) for x in row[1:])
        assert best["retention"] == F(19, 20)
        assert best["gross_net"] == 47
        checks += 4

    # q=.03: first grid point n=34 fails R=47; n=40 is the first feasible.
    found = mode_b_candidates("0.03", R_max="47")
    assert found[0]["n"] == 40
    best = found[0]
    assert (best["L"], best["b"], best["s_min"], best["c"], best["V_min"]) == (
        F("1.20"), F("0.24"), F("1.38"), F("0.06"), F("2.82")
    )
    assert best["gross_net"] == 47 and best["retention"] == F(19, 20)
    checks += 3

    # A looser ratio cap admits n=34, with actual retention above 95%.
    loose = mode_b_candidates("0.03", R_max="100")[0]
    assert loose["n"] == 34
    assert (loose["L"], loose["b"], loose["s_min"], loose["c"], loose["V_min"]) == (
        F("1.02"), F("0.21"), F("1.20"), F("0.03"), F("2.43")
    )
    assert loose["retention"] == F(33, 34) and loose["gross_net"] == 81
    checks += 2

    # No solution below the universal Gross/Net floor; none for q>.25.
    assert mode_b_candidates("0.03", R_max="46") == []
    assert mode_b_candidates("0.26", R_max="100") == []
    checks += 2

    # Exact three-limit boundary and just-below counterexamples.
    exact = mode_b_candidates("0.03", S_max="1.38", V_max="2.82", R_max="47")
    assert exact and exact[0]["n"] == 40
    assert mode_b_candidates("0.03", S_max="1.37", V_max="2.82", R_max="47") == []
    assert mode_b_candidates("0.03", S_max="1.38", V_max="2.81", R_max="47") == []
    checks += 3

    # Every candidate satisfies the exact inequalities; larger SELL worsens ratio.
    for q in ("0.01", "0.03", "0.05", "0.10", "0.15", "0.20", "0.25"):
        for row in mode_b_candidates(q, R_max="100"):
            assert row["retention"] >= F(19, 20)
            assert row["c"] > 0
            assert row["gross_net"] >= 47
            if row["k_max"] > row["k_min"]:
                n, j, k = row["n"], row["j"], row["k_min"]
                ratio_next = F(n + j + k + 1, n + j - k - 1)
                assert ratio_next > row["gross_net"]
            checks += 4
    return checks


if __name__ == "__main__":
    print(f"PLAN-047 exact Fraction checks: {verify()} checks; PASS")
