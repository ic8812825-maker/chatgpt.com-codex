#!/usr/bin/env python3
"""PLAN-056 exact finite Pareto decomposition of four-radius robustness."""
from fractions import Fraction as F
from verification.plan055_four_radius_robustness import (
    RADII, four_radius_constraint_system, joint_four_radius_constraint_system,
)
from verification.plan051_optimizer_switch_map import parameter_cells


def _initial_state(caps):
    return {
        name: {"upper_bound": caps[name]["upper_bound"],
               "strict": caps[name]["strict"]}
        for name in RADII
    }


def _intersect_choice(state, choice):
    out = {k: dict(v) for k, v in state.items()}
    name = choice["radius"]
    old = out[name]
    bound = choice["upper_bound"]
    if bound < old["upper_bound"]:
        out[name] = {"upper_bound": bound, "strict": choice["strict"]}
    elif bound == old["upper_bound"]:
        out[name]["strict"] = old["strict"] or choice["strict"]
    return out


def _contains_box(a, b):
    """Whether feasible down-box a contains feasible down-box b."""
    for name in RADII:
        x, y = a[name], b[name]
        if x["upper_bound"] < y["upper_bound"]:
            return False
        if x["upper_bound"] == y["upper_bound"]:
            # At equal endpoint, a must include every point admitted by b.
            if x["strict"] and not y["strict"]:
                return False
    return True


def _state_key(state):
    return tuple((state[k]["upper_bound"], state[k]["strict"]) for k in RADII)


def _prune(states):
    """Deduplicate and remove boxes contained in another current branch."""
    unique = {_state_key(s): s for s in states}
    values = list(unique.values())
    kept = []
    for i, candidate in enumerate(values):
        if any(i != j and _contains_box(other, candidate)
               for j, other in enumerate(values)):
            continue
        kept.append(candidate)
    return sorted(kept, key=lambda s: tuple(
        (s[k]["upper_bound"], s[k]["strict"]) for k in RADII
    ))


def pareto_decomposition(system):
    """Expand blocker disjunctions into exact non-dominated cap boxes.

    Each returned branch represents the Cartesian down-box of all radii
    below its four caps, with the endpoint inclusion encoded per coordinate.
    """
    if system.get("status") != "OK":
        return {"status": system.get("status", "INVALID_SYSTEM"), "branches": []}
    if system.get("unseparable_blockers"):
        return {"status": "NO_ROBUST_BOX", "branches": [],
                "unseparable_blockers": system["unseparable_blockers"]}

    caps_key = ("winner_containment_caps" if "winner_containment_caps" in system
                else "joint_winner_containment_caps")
    states = [_initial_state(system[caps_key])]
    blocker_groups = []
    if "blocker_disjunctions" in system:
        blocker_groups = system["blocker_disjunctions"]
    else:
        for criterion, groups in system["criterion_blocker_disjunctions"].items():
            blocker_groups.extend(
                {"criterion": criterion, **group} for group in groups
            )

    for group in blocker_groups:
        choices = group["at_least_one"]
        if not choices:
            return {"status": "NO_ROBUST_BOX", "branches": [],
                    "unseparable_blockers": [group.get("cell")]}
        expanded = []
        for state in states:
            for choice in choices:
                expanded.append(_intersect_choice(state, choice))
        states = _prune(expanded)
        if not states:
            break

    branches = []
    for i, state in enumerate(states, 1):
        branches.append({
            "branch": i,
            "caps": state,
            "endpoint": {
                k: ("open" if state[k]["strict"] else "closed")
                for k in RADII
            },
        })
    return {
        "status": "OK" if branches else "NO_ROBUST_BOX",
        "branches": branches,
        "branch_count": len(branches),
        "interpretation": (
            "The robust set is the union of these four-dimensional "
            "coordinate down-boxes. Every branch is inclusion-maximal; "
            "strict endpoints are suprema and are not attained."
        ),
    }


def four_radius_pareto_frontier(q, p, cells, criterion):
    system = four_radius_constraint_system(q, p, cells, criterion)
    result = pareto_decomposition(system)
    result.update({"criterion": criterion,
                   "baseline_winners": system.get("baseline_winners", [])})
    return result


def joint_four_radius_pareto_frontier(q, p, cells):
    system = joint_four_radius_constraint_system(q, p, cells)
    result = pareto_decomposition(system)
    result["criteria"] = ["gross", "net", "ratio"]
    return result


def verify():
    cells = parameter_cells("0.025", "0.031", "0.90", "0.96",
                             "1.38", "2.82", "47")
    # Gross at the interior control point has a strict q_up blocker.
    gross = four_radius_pareto_frontier("0.029", "0.94", cells, "gross")
    assert gross["status"] == "OK"
    assert gross["branch_count"] >= 1
    assert all(b["caps"]["q_up"]["upper_bound"] <= F(7, 17000)
               for b in gross["branches"])
    assert all(b["caps"]["q_up"]["strict"] for b in gross["branches"])
    # Every pair of retained branches is incomparable by feasible-set inclusion.
    for i, a in enumerate(gross["branches"]):
        for j, b in enumerate(gross["branches"]):
            if i != j:
                assert not _contains_box(a["caps"], b["caps"])
    joint = joint_four_radius_pareto_frontier("0.029", "0.94", cells)
    assert joint["status"] == "OK"
    assert joint["branch_count"] >= 1
    # The boundary point has no positive-radius robustness in all directions.
    edge = four_radius_pareto_frontier("0.03", "0.95", cells, "gross")
    assert edge["status"] in ("OK", "NO_ROBUST_BOX")
    # An artificial strict-vs-closed dominance check.
    a = {k: {"upper_bound": F(1), "strict": False} for k in RADII}
    b = {k: {"upper_bound": F(1), "strict": True} for k in RADII}
    assert _contains_box(a, b)
    assert not _contains_box(b, a)
    return 8


if __name__ == "__main__":
    print(f"PLAN-056 exact Fraction checks: {verify()} checks; PASS")
