#!/usr/bin/env python3
"""PLAN-054 exact symmetric (q,p) robustness Pareto envelope."""
from fractions import Fraction as F
from verification.plan051_optimizer_switch_map import active_at, frac
from verification.plan053_two_dimensional_robustness import _objective, _better_or_tied


def _p_separation(cell, p):
    """Return (safe radius threshold, threshold inclusive) for p-only separation.

    None means p already belongs to the blocker interval, so p cannot separate it.
    """
    if p < cell["p_low"]:
        return cell["p_low"] - p, not cell["p_low_inclusive"]
    if p > cell["p_high"]:
        return p - cell["p_high"], False
    return None, False


def symmetric_pareto_frontier(q, p, cells, criterion):
    """Exact piecewise q-radius supremum as a function of symmetric p radius.

    The output is an upper envelope, not a promise that its boundary is attained.
    All arithmetic is Fraction. Strict inequalities are retained explicitly.
    """
    q, p = frac(q), frac(p)
    active = active_at(q, p, cells)
    if not active:
        return {"status": "NO_BASELINE_SOLUTION"}
    values = [_objective(c, criterion) for c in active]
    best = min(values) if criterion in ("gross", "ratio") else max(values)
    winners = [c for c in active if _objective(c, criterion) == best]
    winner_ids = {(c["n"], c["d"]) for c in winners}

    q_cap = min(min(q-c["q_low"], c["q_high"]-q) for c in winners)
    p_cap = min(min(p-c["p_low"], c["p_high"]-p) for c in winners)
    p_cap_inclusive = all(
        p-p_cap > c["p_low"] or
        (p-p_cap == c["p_low"] and c["p_low_inclusive"])
        for c in winners
    )

    blockers = []
    for c in cells:
        if (c["n"], c["d"]) in winner_ids or not _better_or_tied(c, best, criterion):
            continue
        if q < c["q_low"]:
            q_gap = c["q_low"] - q
        elif q > c["q_high"]:
            q_gap = q - c["q_high"]
        else:
            q_gap = None  # q already intersects the blocker
        p_gap, p_safe_inclusive = _p_separation(c, p)
        blockers.append({
            "cell": (c["n"], c["d"]),
            "q_gap": q_gap,
            "p_safe_radius": p_gap,
            "p_safe_inclusive": p_safe_inclusive,
        })

    events = {F(0), p_cap}
    for b in blockers:
        if b["p_safe_radius"] is not None and 0 <= b["p_safe_radius"] <= p_cap:
            events.add(b["p_safe_radius"])
    events = sorted(events)

    def envelope_at(dp):
        active_q_limits = []
        impossible = []
        for b in blockers:
            pg = b["p_safe_radius"]
            p_still_separates = (
                pg is not None and
                (dp < pg or (dp == pg and b["p_safe_inclusive"]))
            )
            if p_still_separates:
                continue
            if b["q_gap"] is None or b["q_gap"] == 0:
                impossible.append(b["cell"])
            else:
                active_q_limits.append((b["q_gap"], b["cell"]))
        if impossible:
            return {
                "p_radius": dp, "feasible": False,
                "blocking_cells": sorted(impossible),
            }
        limit = min([q_cap] + [x[0] for x in active_q_limits])
        strict_cells = sorted(x[1] for x in active_q_limits if x[0] == limit)
        q_inclusive = not strict_cells and limit == q_cap
        return {
            "p_radius": dp, "feasible": True,
            "q_radius_supremum": limit,
            "q_radius_inclusive": q_inclusive,
            "active_q_blockers": strict_cells,
        }

    strata = []
    # Singletons and open intervals are separate because open/closed boundaries matter.
    for i, point in enumerate(events):
        strata.append({
            "p_interval": (point, point),
            "left_inclusive": True, "right_inclusive": True,
            "envelope": envelope_at(point),
        })
        if i + 1 < len(events):
            nxt = events[i+1]
            mid = (point+nxt)/2
            strata.append({
                "p_interval": (point, nxt),
                "left_inclusive": False, "right_inclusive": False,
                "envelope": envelope_at(mid),
            })

    return {
        "status": "OK",
        "criterion": criterion,
        "baseline_winners": sorted(winner_ids),
        "q_winner_containment_cap": q_cap,
        "p_winner_containment_cap": p_cap,
        "p_cap_inclusive": p_cap_inclusive,
        "breakpoints": events,
        "strata": strata,
        "blockers": blockers,
        "interpretation": (
            "Each stratum gives the exact q-radius supremum for its p-radius "
            "interval. A strict q bound is a non-attained supremum; do not "
            "combine separate coordinate suprema as an attainable pair."
        ),
    }


def symmetric_joint_pareto_frontier(q, p, cells):
    """Common symmetric-box envelope preserving Gross, Net and Gross/Net together."""
    criteria = ("gross", "net", "ratio")
    results = {name: symmetric_pareto_frontier(q, p, cells, name)
               for name in criteria}
    if any(result["status"] != "OK" for result in results.values()):
        return {"status": "NO_COMMON_BASELINE_SOLUTION"}
    p_cap = min(result["p_winner_containment_cap"] for result in results.values())
    p_cap_inclusive = all(
        result["p_winner_containment_cap"] > p_cap or result["p_cap_inclusive"]
        for result in results.values()
        if result["p_winner_containment_cap"] == p_cap
    )
    events = {F(0), p_cap}
    for result in results.values():
        events.update(x for x in result["breakpoints"] if 0 <= x <= p_cap)
    events = sorted(events)

    def at(dp):
        envelopes = {}
        for name, result in results.items():
            found = None
            for stratum in result["strata"]:
                lo, hi = stratum["p_interval"]
                if lo == hi == dp or lo < dp < hi:
                    found = stratum["envelope"]
                    break
            if found is None or not found["feasible"]:
                return {"p_radius": dp, "feasible": False,
                        "criteria": envelopes, "failed_criterion": name}
            envelopes[name] = found
        q_limit = min(x["q_radius_supremum"] for x in envelopes.values())
        strict = [
            name for name, value in envelopes.items()
            if value["q_radius_supremum"] == q_limit
            and not value["q_radius_inclusive"]
        ]
        return {
            "p_radius": dp, "feasible": True,
            "q_radius_supremum": q_limit,
            "q_radius_inclusive": not strict,
            "strict_criteria_at_q_limit": list(strict),
            "criteria": envelopes,
        }

    strata = []
    for i, point in enumerate(events):
        strata.append({"p_interval": (point, point),
                       "left_inclusive": True, "right_inclusive": True,
                       "envelope": at(point)})
        if i + 1 < len(events):
            nxt = events[i+1]
            strata.append({"p_interval": (point, nxt),
                           "left_inclusive": False, "right_inclusive": False,
                           "envelope": at((point+nxt)/2)})
    return {
        "status": "OK",
        "criteria": list(criteria),
        "p_winner_containment_cap": p_cap,
        "p_cap_inclusive": p_cap_inclusive,
        "breakpoints": events,
        "strata": strata,
        "interpretation": "Intersection of all three criterion-specific robust regions; strictness is inherited from every criterion attaining the joint q bound.",
    }


def verify():
    from verification.plan051_optimizer_switch_map import parameter_cells
    cells = parameter_cells("0.025", "0.031", "0.90", "0.96", "1.38", "2.82", "47")
    # Example with a genuine q/p trade-off: blocker (48,44) lies below baseline p.
    r = symmetric_pareto_frontier("0.0252", "0.917", cells, "net")
    assert r["status"] == "OK"
    assert r["baseline_winners"] == [(40, 37), (41, 38), (42, 39), (43, 40),
                                      (44, 41), (45, 42), (46, 43), (47, 44)]
    assert F(1, 3000) in r["breakpoints"]
    point = next(x for x in r["strata"]
                 if x["p_interval"] == (F(1,3000), F(1,3000)))
    assert point["envelope"]["feasible"]
    assert point["envelope"]["q_radius_supremum"] == F(3,140000)
    assert not point["envelope"]["q_radius_inclusive"]
    # Immediately below the breakpoint the full winner-containment q cap applies.
    below = next(x for x in r["strata"]
                 if x["p_interval"] == (F(0), F(1,3000)))
    assert below["envelope"]["q_radius_supremum"] == F(1,5000)
    assert below["envelope"]["q_radius_inclusive"]
    # Existing PLAN-053 control point: blocker is already in p, so q restriction
    # applies for every p radius, not just after a positive p threshold.
    c = symmetric_pareto_frontier("0.029", "0.94", cells, "gross")
    assert c["strata"][0]["envelope"]["q_radius_supremum"] == F(7,17000)
    assert not c["strata"][0]["envelope"]["q_radius_inclusive"]
    joint = symmetric_joint_pareto_frontier("0.0252", "0.917", cells)
    assert joint["status"] == "OK"
    assert joint["criteria"] == ["gross", "net", "ratio"]
    return 10


if __name__ == "__main__":
    print(f"PLAN-054 exact Fraction checks: {verify()} checks; PASS")
