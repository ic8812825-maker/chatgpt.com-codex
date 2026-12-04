#!/usr/bin/env python3
"""Exact discrete optimizer for net 30/70 under parameterized costs."""
from fractions import Fraction


def candidate_metrics(lot, small, cost_return, cost_continuation):
    nr = lot - small - cost_return
    nc = lot + small - cost_continuation
    total = nr + nc
    if total <= 0:
        share = None
    else:
        share = nr / total
    return {
        "lot": lot, "small": small, "old_main": lot, "new_main": lot,
        "total_volume": 2 * lot + small,
        "net_return": nr, "net_continuation": nc,
        "return_share": share,
        "continuation_share": (1 - share) if share is not None else None,
        "share_error": abs(share - Fraction(3, 10)) if share is not None else None,
        "continuation_advantage": nc - nr,
        "feasible": nr > 0 and nc > 0 and nc > nr,
    }


def optimize_for_lot(lot, cost_return, cost_continuation, step=Fraction(1, 100)):
    if lot <= 0 or step <= 0 or cost_return < 0 or cost_continuation < 0:
        raise ValueError("invalid lot, step, or costs")
    ideal = (4 * lot - 7 * cost_return + 3 * cost_continuation) / 10
    max_units = (lot / step).__floor__()
    candidates = []
    for units in range(1, max_units):
        small = units * step
        row = candidate_metrics(lot, small, cost_return, cost_continuation)
        if row["feasible"]:
            candidates.append(row)
    candidates.sort(key=lambda r: (
        r["share_error"], -r["net_continuation"], r["total_volume"]
    ))
    return {"ideal_small": ideal, "best": candidates[0] if candidates else None,
            "feasible_count": len(candidates)}


def optimize_grid(cost_return, cost_continuation,
                  min_lot=Fraction(1), max_lot=Fraction(5),
                  step=Fraction(1, 100)):
    if min_lot > max_lot or step <= 0:
        raise ValueError("invalid grid")
    rows = []
    units = 0
    lot = min_lot
    while lot <= max_lot:
        result = optimize_for_lot(lot, cost_return, cost_continuation, step)
        rows.append(result)
        units += 1
        lot = min_lot + units * step
    return rows


def verify():
    checks = 0
    # Zero-cost exact grid: 81 of 401 main-lot sizes hit exact 30/70.
    exact = 0
    for cents in range(100, 501):
        lot = Fraction(cents, 100)
        result = optimize_for_lot(lot, Fraction(0), Fraction(0))
        assert result["best"] is not None
        row = result["best"]
        assert row["old_main"] == row["new_main"] == lot
        assert row["net_return"] > 0 and row["net_continuation"] > 0
        assert row["net_continuation"] > row["net_return"]
        if row["share_error"] == 0:
            exact += 1
        checks += 4
    assert exact == 81
    checks += 1

    # Equal and asymmetric costs preserve all strict filters.
    for lot in (Fraction(1), Fraction(2), Fraction(5)):
        for cr, cc in ((Fraction(1, 100), Fraction(1, 100)),
                       (Fraction(1, 100), Fraction(7, 300))):
            result = optimize_for_lot(lot, cr, cc)
            if result["best"] is not None:
                row = result["best"]
                assert row["feasible"]
                assert row["net_return"] > 0
                assert row["net_continuation"] > row["net_return"]
                checks += 3

    # Large return-branch costs can make every grid candidate infeasible.
    none = optimize_for_lot(Fraction(1), Fraction(99, 100), Fraction(0))
    assert none["best"] is None
    checks += 1

    # The continuous formula is exact for equal costs.
    lot, cost = Fraction(5, 2), Fraction(1, 20)
    result = optimize_for_lot(lot, cost, cost)
    assert result["ideal_small"] == Fraction(49, 50)
    assert result["best"]["small"] == Fraction(49, 50)
    assert result["best"]["share_error"] == 0
    checks += 3
    return checks


if __name__ == "__main__":
    print(f"PLAN-068 exact checks: {verify()}")
