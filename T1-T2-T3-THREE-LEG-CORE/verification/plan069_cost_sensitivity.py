#!/usr/bin/env python3
"""Exact sensitivity audit for net 30/70 under proportional cost scenarios."""
from fractions import Fraction


SCENARIOS = {
    "zero": (Fraction(0), Fraction(0)),
    "equal_1pct": (Fraction(1, 100), Fraction(1, 100)),
    "equal_5pct": (Fraction(5, 100), Fraction(5, 100)),
    "equal_10pct": (Fraction(10, 100), Fraction(10, 100)),
    "return_1_cont_5": (Fraction(1, 100), Fraction(5, 100)),
    "return_1_cont_10": (Fraction(1, 100), Fraction(10, 100)),
}


def candidate(lot, small, return_ratio, continuation_ratio):
    cr = lot * return_ratio
    cc = lot * continuation_ratio
    nr = lot - small - cr
    nc = lot + small - cc
    total = nr + nc
    share = nr / total if total > 0 else None
    return {
        "lot": lot, "old_main": lot, "new_main": lot, "small": small,
        "return_cost": cr, "continuation_cost": cc,
        "net_return": nr, "net_continuation": nc,
        "return_share": share,
        "share_error": abs(share - Fraction(3, 10)) if share is not None else None,
        "continuation_advantage": nc - nr,
        "total_volume": 2 * lot + small,
        "feasible": nr > 0 and nc > 0 and nc > nr,
    }


def optimize(lot, return_ratio, continuation_ratio,
             lot_step=Fraction(1, 100)):
    if lot <= 0 or lot_step <= 0:
        raise ValueError("lot and lot_step must be positive")
    if return_ratio < 0 or continuation_ratio < 0:
        raise ValueError("cost ratios must be non-negative")
    ideal = lot * (4 - 7 * return_ratio + 3 * continuation_ratio) / 10
    max_units = (lot / lot_step).__floor__()
    rows = []
    for units in range(1, max_units):
        row = candidate(lot, units * lot_step,
                        return_ratio, continuation_ratio)
        if row["feasible"]:
            rows.append(row)
    rows.sort(key=lambda row: (
        row["share_error"], -row["net_continuation"], row["total_volume"]
    ))
    return {"ideal_small": ideal, "best": rows[0] if rows else None,
            "feasible_count": len(rows)}


def verify():
    checks = 0
    exact_counts = {}
    for name, (ur, uc) in SCENARIOS.items():
        exact = 0
        for cents in range(100, 501):
            lot = Fraction(cents, 100)
            result = optimize(lot, ur, uc)
            row = result["best"]
            assert row is not None, (name, lot)
            assert row["old_main"] == row["new_main"] == lot
            assert row["small"] > 0 and row["small"] < lot
            assert row["small"] * 100 == int(row["small"] * 100)
            assert row["net_return"] > 0
            assert row["net_continuation"] > 0
            assert row["net_continuation"] > row["net_return"]
            assert row["return_share"] > 0
            assert row["return_share"] < Fraction(1, 2)
            assert result["ideal_small"] == lot * (4 - 7 * ur + 3 * uc) / 10
            exact += row["share_error"] == 0
            checks += 8
        exact_counts[name] = exact
    assert exact_counts == {
        "zero": 81, "equal_1pct": 2, "equal_5pct": 9,
        "equal_10pct": 17, "return_1_cont_5": 4,
        "return_1_cont_10": 0,
    }
    checks += 6

    # Closed-form normalized advantage and equal-cost target scaling.
    for lot_cents in range(100, 501):
        lot = Fraction(lot_cents, 100)
        for ur, uc in SCENARIOS.values():
            result = optimize(lot, ur, uc)
            row = result["best"]
            assert row["continuation_advantage"] == (
                2 * row["small"] - lot * uc + lot * ur
            )
            checks += 1
        for u in (Fraction(1, 100), Fraction(5, 100), Fraction(1, 10)):
            ideal = lot * (4 - 7*u + 3*u) / 10
            assert ideal == Fraction(2, 5) * lot * (1-u)
            checks += 1
    return checks


if __name__ == "__main__":
    print(f"PLAN-069 exact checks: {verify()}")
