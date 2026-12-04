#!/usr/bin/env python3
"""PLAN-053 exact two-dimensional robust rectangles for optimizer sets."""
from fractions import Fraction as F

from verification.plan051_optimizer_switch_map import active_at, frac


def _objective(cell, criterion):
    if criterion == "gross":
        return cell["gross_coefficient"]
    if criterion == "net":
        return cell["net_coefficient"]
    if criterion == "ratio":
        return cell["gross_net"]
    raise ValueError("criterion must be gross, net, or ratio")


def _better_or_tied(cell, best_value, criterion):
    value = _objective(cell, criterion)
    return value <= best_value if criterion in ("gross", "ratio") else value >= best_value


def _p_intersects_closed_box(cell, p_low, p_high):
    lo = max(cell["p_low"], p_low)
    hi = min(cell["p_high"], p_high)
    if lo < hi:
        return True
    if lo > hi:
        return False
    # At a single touching point, the cell owns it unless it is its open lower edge.
    return lo > cell["p_low"] or cell["p_low_inclusive"]


def _rect_intersects_cell(cell, q_low, q_high, p_low, p_high):
    q_hit = max(cell["q_low"], q_low) <= min(cell["q_high"], q_high)
    return q_hit and _p_intersects_closed_box(cell, p_low, p_high)


def _winner_contains_box(cell, q_low, q_high, p_low, p_high):
    q_ok = cell["q_low"] <= q_low and q_high <= cell["q_high"]
    p_lower_ok = (
        p_low > cell["p_low"]
        or (p_low == cell["p_low"] and cell["p_low_inclusive"])
    )
    p_ok = p_lower_ok and p_high <= cell["p_high"]
    return q_ok and p_ok


def rectangle_robustness(
    q, p, cells, criterion,
    delta_q_down, delta_q_up, delta_p_down, delta_p_up,
):
    """Check a closed axis-aligned box around (q,p) exactly.

    Every baseline winner must contain the entire box. Every nonwinner whose
    objective is better than or tied with the baseline optimum must be disjoint
    from the entire box. Worse cells are irrelevant to the exact winner set.
    """
    q, p = frac(q), frac(p)
    dq0, dq1, dp0, dp1 = map(
        frac, (delta_q_down, delta_q_up, delta_p_down, delta_p_up)
    )
    if min(dq0, dq1, dp0, dp1) < 0:
        raise ValueError("rectangle radii must be nonnegative")
    active = active_at(q, p, cells)
    if not active:
        return {"status": "NO_BASELINE_SOLUTION", "robust": False}

    values = [_objective(c, criterion) for c in active]
    best = min(values) if criterion in ("gross", "ratio") else max(values)
    winners = [c for c in active if _objective(c, criterion) == best]
    winner_ids = {(c["n"], c["d"]) for c in winners}

    q_low, q_high = q - dq0, q + dq1
    p_low, p_high = p - dp0, p + dp1
    winner_failures = [
        (c["n"], c["d"]) for c in winners
        if not _winner_contains_box(c, q_low, q_high, p_low, p_high)
    ]
    blockers = [
        c for c in cells
        if (c["n"], c["d"]) not in winner_ids
        and _better_or_tied(c, best, criterion)
    ]
    blocker_hits = [
        (c["n"], c["d"]) for c in blockers
        if _rect_intersects_cell(c, q_low, q_high, p_low, p_high)
    ]
    return {
        "status": "OK",
        "criterion": criterion,
        "baseline_winners": sorted(winner_ids),
        "best_value": best,
        "box": {
            "q_low": q_low, "q_high": q_high,
            "p_low": p_low, "p_high": p_high,
        },
        "winner_containment_failures": winner_failures,
        "entering_better_or_tied_blockers": sorted(blocker_hits),
        "robust": not winner_failures and not blocker_hits,
    }


def rectangle_constraint_system(q, p, cells, criterion):
    """Return exact containment/disjunction constraints for all robust boxes.

    For each blocker, the box must be disjoint from that cell in q OR p.
    q-cell intervals are closed. p-cell lower boundaries retain their
    open/closed flag; p upper boundaries are closed.
    """
    q, p = frac(q), frac(p)
    active = active_at(q, p, cells)
    if not active:
        return {"status": "NO_BASELINE_SOLUTION"}
    vals = [_objective(c, criterion) for c in active]
    best = min(vals) if criterion in ("gross", "ratio") else max(vals)
    winners = [c for c in active if _objective(c, criterion) == best]
    winner_ids = {(c["n"], c["d"]) for c in winners}
    blockers = [
        c for c in cells
        if (c["n"], c["d"]) not in winner_ids
        and _better_or_tied(c, best, criterion)
    ]
    return {
        "status": "OK",
        "criterion": criterion,
        "baseline_winners": sorted(winner_ids),
        "best_value": best,
        "winner_containment": [
            {
                "cell": (c["n"], c["d"]),
                "q_low_at_least": c["q_low"],
                "q_high_at_most": c["q_high"],
                "p_low_greater_than": c["p_low"] if not c["p_low_inclusive"] else None,
                "p_low_at_least": c["p_low"] if c["p_low_inclusive"] else None,
                "p_high_at_most": c["p_high"],
            }
            for c in winners
        ],
        "blocker_disjunctions": [
            {
                "cell": (c["n"], c["d"]),
                "q_disjoint": (
                    f"q_box_high < {c['q_low']} OR q_box_low > {c['q_high']}"
                ),
                "p_disjoint": (
                    (f"p_box_high <= {c['p_low']}" if not c["p_low_inclusive"]
                     else f"p_box_high < {c['p_low']}")
                    + f" OR p_box_low > {c['p_high']}"
                ),
            }
            for c in blockers
        ],
    }


def symmetric_rectangle_suprema(q, p, cells, criterion):
    """Coordinate upper bounds and strictness for a centered symmetric box.

    The result is a system of exact constraints, not a scalarized q/p distance.
    It reports the q/p suprema separately and notes whether a blocker makes
    the q supremum unattainable for a closed box.
    """
    q, p = frac(q), frac(p)
    active = active_at(q, p, cells)
    if not active:
        return {"status": "NO_BASELINE_SOLUTION"}
    vals = [_objective(c, criterion) for c in active]
    best = min(vals) if criterion in ("gross", "ratio") else max(vals)
    winners = [c for c in active if _objective(c, criterion) == best]
    winner_ids = {(c["n"], c["d"]) for c in winners}

    q_cap = min(
        min(q - c["q_low"], c["q_high"] - q) for c in winners
    )
    p_cap = min(
        min(p - c["p_low"], c["p_high"] - p) for c in winners
    )
    q_strict_blockers = []
    p_constraints = []
    for c in cells:
        if (c["n"], c["d"]) in winner_ids or not _better_or_tied(c, best, criterion):
            continue
        # A centered q-box first touches this closed q interval at this radius.
        if q < c["q_low"]:
            q_gap = c["q_low"] - q
        elif q > c["q_high"]:
            q_gap = q - c["q_high"]
        else:
            q_gap = F(0)
        # If p is already in the blocker interval, no p-radius can protect it.
        p_inside = (
            (c["p_low"] < p or
             (c["p_low_inclusive"] and c["p_low"] == p))
            and p <= c["p_high"]
        )
        if p_inside:
            q_strict_blockers.append({
                "cell": (c["n"], c["d"]),
                "q_radius_strictly_less_than": q_gap,
            })
        else:
            if p < c["p_low"]:
                p_gap = c["p_low"] - p
                # Open p lower boundary permits touching without intersection.
                p_strict = c["p_low_inclusive"]
            elif p > c["p_high"]:
                p_gap = p - c["p_high"]
                p_strict = True
            else:
                p_gap, p_strict = F(0), False
            p_constraints.append({
                "cell": (c["n"], c["d"]),
                "p_radius_at_most": p_gap,
                "p_radius_strict": p_strict,
                "q_radius_must_be_less_than": q_gap,
            })
    q_block = min(
        (x["q_radius_strictly_less_than"] for x in q_strict_blockers),
        default=None,
    )
    return {
        "status": "OK",
        "criterion": criterion,
        "baseline_winners": sorted(winner_ids),
        "symmetric_q_radius_supremum_from_winner_containment": q_cap,
        "symmetric_p_radius_supremum_from_winner_containment": p_cap,
        "q_radius_strict_blockers": q_strict_blockers,
        "nearest_strict_q_blocker_supremum": q_block,
        "p_blocker_tradeoff_constraints": p_constraints,
        "warning": "No single largest rectangle is implied; strict blocker boundaries can make a supremum unattainable.",
    }


def verify():
    cells = __import__(
        "verification.plan051_optimizer_switch_map",
        fromlist=["parameter_cells"],
    ).parameter_cells(
        "0.025", "0.031", "0.90", "0.96",
        "1.38", "2.82", "47",
    )
    q, p = F("0.029"), F("0.94")
    expected = [(n, n - 2) for n in range(35, 41)]
    # At p=0.94, the active cells have d=n-2 for n=35..40.
    from verification.plan051_optimizer_switch_map import active_at
    active_ids = sorted((c["n"], c["d"]) for c in active_at(q, p, cells))
    assert active_ids == expected

    # Gross and ratio have the unique winner (35,33); Net ties all six.
    for criterion, winners in (
        ("gross", [(35, 33)]),
        ("ratio", [(35, 33)]),
        ("net", expected),
    ):
        result = rectangle_robustness(
            q, p, cells, criterion,
            "0.0002", "0.0002", "0.001", "0.001",
        )
        assert result["robust"], (criterion, result)
        assert result["baseline_winners"] == winners

    # The n=34 blocker is entered if q radius reaches 1/34 - 0.029.
    gap = F(1, 34) - q
    assert gap == F(7, 17000)
    fails = rectangle_robustness(
        q, p, cells, "gross",
        "0", gap, "0.001", "0.001",
    )
    assert not fails["robust"]
    assert (34, 32) in fails["entering_better_or_tied_blockers"]

    # A rectangle extending beyond the winner intersection must fail.
    fails2 = rectangle_robustness(
        q, p, cells, "gross",
        "0", "0.0002", "0", "0.004",
    )
    assert not fails2["robust"]
    assert (35, 33) in fails2["winner_containment_failures"]

    # At the PLAN-051 edge point no positive symmetric rectangle can fit.
    edge = symmetric_rectangle_suprema("0.03", "0.95", cells, "gross")
    assert edge["status"] == "OK"
    assert edge["symmetric_q_radius_supremum_from_winner_containment"] == 0
    assert edge["symmetric_p_radius_supremum_from_winner_containment"] == 0
    return 12


if __name__ == "__main__":
    print(f"PLAN-053 exact Fraction checks: {verify()} checks; PASS")
