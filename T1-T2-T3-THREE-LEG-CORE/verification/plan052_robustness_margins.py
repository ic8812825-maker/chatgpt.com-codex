#!/usr/bin/env python3
"""PLAN-052 exact coordinate robustness margins for admissibility and optimizers."""
from fractions import Fraction as F

from verification.plan051_optimizer_switch_map import (
    active_at, frac, parameter_cells, optimizer_at,
)


def _contains_p(cell, p):
    return ((cell["p_low"] < p or
             (cell["p_low_inclusive"] and cell["p_low"] == p))
            and p <= cell["p_high"])


def _objective(cell, criterion):
    if criterion == "gross":
        return cell["gross_coefficient"]
    if criterion == "net":
        return cell["net_coefficient"]
    if criterion == "ratio":
        return cell["gross_net"]
    raise ValueError("criterion must be gross, net, or ratio")


def _is_better_or_tied(candidate, best, criterion):
    value, target = _objective(candidate, criterion), _objective(best, criterion)
    return value <= target if criterion in ("gross", "ratio") else value >= target


def cell_slacks(q, p, cell):
    """Coordinate slacks to this cell's own rectangle; p lower may be open."""
    q, p = frac(q), frac(p)
    return {
        "q_down": q - cell["q_low"],
        "q_up": cell["q_high"] - q,
        "p_down_infimum": p - cell["p_low"],
        "p_up": cell["p_high"] - p,
        "p_lower_boundary_inclusive": cell["p_low_inclusive"],
        "p_upper_boundary_inclusive": True,
    }


def _interval_distance_below(x, lo):
    return lo - x if x < lo else None


def _interval_distance_above(x, hi):
    return x - hi if x > hi else None


def optimizer_axis_margin(q, p, cells, criterion, axis):
    """Infimum distance in one coordinate, holding the other coordinate fixed.

    Margin preserves the complete set of globally optimal (n,d) cells, including
    ties. Returns directional distances and the cells that bound each direction.
    A zero distance means an immediate switch/entry at the current boundary.
    """
    q, p = frac(q), frac(p)
    if axis not in ("q", "p"):
        raise ValueError("axis must be q or p")
    active = active_at(q, p, cells)
    if not active:
        return {"status": "NO_BASELINE_SOLUTION", "criterion": criterion, "axis": axis}

    vals = [_objective(c, criterion) for c in active]
    best_value = (min(vals) if criterion in ("gross", "ratio") else max(vals))
    winners = [c for c in active if _objective(c, criterion) == best_value]
    winner_ids = [(c["n"], c["d"]) for c in winners]

    if axis == "q":
        lower = max(c["q_low"] for c in winners)
        upper = min(c["q_high"] for c in winners)
        down = q - lower
        up = upper - q
        down_sources = [c for c in winners if c["q_low"] == lower]
        up_sources = [c for c in winners if c["q_high"] == upper]
        blockers = [c for c in cells if (c["n"], c["d"]) not in winner_ids
                    and _is_better_or_tied(c, winners[0], criterion)
                    and _contains_p(c, p)]
        for c in blockers:
            if q < c["q_low"]:
                dist = c["q_low"] - q
                if down is None or False:
                    pass
                # Entry is approached from below by decreasing q only if interval is below;
                # otherwise it limits the upward direction.
                if c["q_low"] > q and (up is None or dist < up):
                    up, up_sources = dist, [c]
            elif q > c["q_high"]:
                dist = q - c["q_high"]
                if down is None or dist < down:
                    down, down_sources = dist, [c]
        return {
            "status": "OK", "criterion": criterion, "axis": axis,
            "baseline_winners": winner_ids, "best_value": best_value,
            "down_infimum": down, "up_infimum": up,
            "down_boundary_cells": [(c["n"], c["d"]) for c in down_sources],
            "up_boundary_cells": [(c["n"], c["d"]) for c in up_sources],
            "interpretation": "infimum coordinate perturbation before winner-set change",
        }

    # p-axis: the q coordinate is fixed; p intervals have open/closed endpoints.
    lower = max(c["p_low"] for c in winners)
    upper = min(c["p_high"] for c in winners)
    down = p - lower
    up = upper - p
    down_sources = [c for c in winners if c["p_low"] == lower]
    up_sources = [c for c in winners if c["p_high"] == upper]
    blockers = [c for c in cells if (c["n"], c["d"]) not in winner_ids
                and _is_better_or_tied(c, winners[0], criterion)
                and c["q_low"] <= q <= c["q_high"]]
    for c in blockers:
        if p < c["p_low"] or (p == c["p_low"] and not c["p_low_inclusive"]):
            dist = c["p_low"] - p
            if up is None or dist < up:
                up, up_sources = dist, [c]
        elif p > c["p_high"]:
            dist = p - c["p_high"]
            if down is None or dist < down:
                down, down_sources = dist, [c]
    return {
        "status": "OK", "criterion": criterion, "axis": axis,
        "baseline_winners": winner_ids, "best_value": best_value,
        "down_infimum": down, "up_infimum": up,
        "down_boundary_cells": [(c["n"], c["d"]) for c in down_sources],
        "up_boundary_cells": [(c["n"], c["d"]) for c in up_sources],
        "interpretation": "infimum coordinate perturbation before winner-set change",
    }


def robustness_report(q, p, cells):
    q, p = frac(q), frac(p)
    active = active_at(q, p, cells)
    result = {
        "point": {"q": q, "p": p},
        "admissibility": [
            {"n": c["n"], "d": c["d"], "slacks": cell_slacks(q, p, c)}
            for c in active
        ],
        "optimizer_margins": {},
    }
    for criterion in ("gross", "net", "ratio"):
        result["optimizer_margins"][criterion] = {
            axis: optimizer_axis_margin(q, p, cells, criterion, axis)
            for axis in ("q", "p")
        }
    return result


def verify():
    cells = parameter_cells(
        "0.025", "0.031", "0.90", "0.96",
        "1.38", "2.82", "47",
    )
    q, p = F("0.03"), F("0.95")
    state = optimizer_at(q, p, cells)
    assert state["active"] == [(40, 38)]
    c = next(c for c in cells if (c["n"], c["d"]) == (40, 38))
    s = cell_slacks(q, p, c)
    assert s["q_down"] == F("0.005") and s["q_up"] == 0
    assert s["p_down_infimum"] == F("0.025") and s["p_up"] == 0
    for criterion in ("gross", "net", "ratio"):
        qm = optimizer_axis_margin(q, p, cells, criterion, "q")
        pm = optimizer_axis_margin(q, p, cells, criterion, "p")
        assert qm["status"] == pm["status"] == "OK"
        assert qm["baseline_winners"] == pm["baseline_winners"] == [(40, 38)]
        assert qm["up_infimum"] == 0
        assert pm["up_infimum"] == 0
    assert optimizer_axis_margin("0.031", "0.95", cells, "gross", "q")["status"] == "NO_BASELINE_SOLUTION"
    return 13


if __name__ == "__main__":
    print(f"PLAN-052 exact Fraction checks: {verify()} checks; PASS")
