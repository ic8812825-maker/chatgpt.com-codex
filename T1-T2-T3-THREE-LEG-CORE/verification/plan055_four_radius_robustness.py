#!/usr/bin/env python3
"""PLAN-055 exact four-radius robustness constraints."""
from fractions import Fraction as F
from verification.plan051_optimizer_switch_map import active_at, frac
from verification.plan053_two_dimensional_robustness import _objective, _better_or_tied

RADII = ("q_down", "q_up", "p_down", "p_up")


def _winner_caps(q, p, winners):
    caps = {name: None for name in RADII}
    strict = {name: False for name in RADII}
    for c in winners:
        bounds = {
            "q_down": (q - c["q_low"], False),
            "q_up": (c["q_high"] - q, False),
            "p_down": (p - c["p_low"], not c["p_low_inclusive"]),
            "p_up": (c["p_high"] - p, False),
        }
        for name, (bound, is_strict) in bounds.items():
            if caps[name] is None or bound < caps[name]:
                caps[name], strict[name] = bound, is_strict
            elif bound == caps[name]:
                strict[name] = strict[name] or is_strict
    return {
        name: {"upper_bound": caps[name], "strict": strict[name]}
        for name in RADII
    }


def _blocker_choices(q, p, cell):
    choices = []
    if q < cell["q_low"]:
        choices.append({
            "radius": "q_up", "upper_bound": cell["q_low"] - q,
            "strict": True, "separation": "box_right_before_closed_q_cell",
        })
    elif q > cell["q_high"]:
        choices.append({
            "radius": "q_down", "upper_bound": q - cell["q_high"],
            "strict": True, "separation": "box_left_after_closed_q_cell",
        })

    if p < cell["p_low"]:
        choices.append({
            "radius": "p_up", "upper_bound": cell["p_low"] - p,
            "strict": cell["p_low_inclusive"],
            "separation": "box_below_p_cell",
        })
    elif p > cell["p_high"]:
        choices.append({
            "radius": "p_down", "upper_bound": p - cell["p_high"],
            "strict": True, "separation": "box_above_closed_p_cell",
        })
    return choices


def four_radius_constraint_system(q, p, cells, criterion):
    """Necessary and sufficient exact constraints for an asymmetric box."""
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
    disjunctions = []
    impossible = []
    for c in blockers:
        choices = _blocker_choices(q, p, c)
        entry = {"cell": (c["n"], c["d"]), "at_least_one": choices}
        if not choices:
            impossible.append(entry["cell"])
        disjunctions.append(entry)
    return {
        "status": "OK",
        "criterion": criterion,
        "baseline_winners": sorted(winner_ids),
        "best_value": best,
        "winner_containment_caps": _winner_caps(q, p, winners),
        "blocker_disjunctions": disjunctions,
        "unseparable_blockers": impossible,
        "feasible_at_zero_radii": not impossible,
        "necessary_and_sufficient": (
            "All four radii are nonnegative, satisfy every winner cap, and "
            "for each blocker at least one listed radius satisfies its "
            "strict/non-strict upper bound."
        ),
    }


def joint_four_radius_constraint_system(q, p, cells):
    """Intersect Gross, Net and Gross/Net robust sets without scalarization."""
    criteria = ("gross", "net", "ratio")
    systems = {name: four_radius_constraint_system(q, p, cells, name)
               for name in criteria}
    if any(x["status"] != "OK" for x in systems.values()):
        return {"status": "NO_COMMON_BASELINE_SOLUTION"}
    caps = {}
    for radius in RADII:
        entries = [x["winner_containment_caps"][radius] for x in systems.values()]
        bound = min(x["upper_bound"] for x in entries)
        strict = any(x["strict"] for x in entries if x["upper_bound"] == bound)
        caps[radius] = {"upper_bound": bound, "strict": strict}
    return {
        "status": "OK",
        "criteria": list(criteria),
        "joint_winner_containment_caps": caps,
        "criterion_blocker_disjunctions": {
            name: systems[name]["blocker_disjunctions"] for name in criteria
        },
        "necessary_and_sufficient": (
            "Satisfy the joint coordinate caps and every blocker disjunction "
            "for each of Gross, Net and Gross/Net. A blocker may be separated "
            "by a different coordinate for different criteria."
        ),
    }


def verify():
    from verification.plan051_optimizer_switch_map import parameter_cells
    cells = parameter_cells("0.025", "0.031", "0.90", "0.96",
                             "1.38", "2.82", "47")
    r = four_radius_constraint_system("0.029", "0.94", cells, "gross")
    assert r["status"] == "OK"
    assert r["baseline_winners"] == [(35, 33)]
    assert r["winner_containment_caps"]["q_up"]["upper_bound"] == F(3, 7000)
    assert r["winner_containment_caps"]["q_down"]["upper_bound"] == F("0.004")
    assert r["winner_containment_caps"]["p_down"]["upper_bound"] == F("0.015")
    assert r["winner_containment_caps"]["p_up"]["upper_bound"] == F("0.01")
    blocker = next(x for x in r["blocker_disjunctions"] if x["cell"] == (34, 32))
    assert {x["radius"] for x in blocker["at_least_one"]} == {"q_up"}
    assert blocker["at_least_one"][0]["upper_bound"] == F(7, 17000)
    assert blocker["at_least_one"][0]["strict"]
    # A blocker below p can be separated by p_down, with strictness from
    # its closed upper p edge; a blocker above p uses p_up and its lower-edge flag.
    j = joint_four_radius_constraint_system("0.029", "0.94", cells)
    assert j["status"] == "OK"
    assert j["criteria"] == ["gross", "net", "ratio"]
    assert set(j["joint_winner_containment_caps"]) == set(RADII)
    # Baseline optimizer cells are retained by a zero-radius box.
    for criterion in ("gross", "net", "ratio"):
        x = four_radius_constraint_system("0.029", "0.94", cells, criterion)
        assert x["feasible_at_zero_radii"]
    return 12


if __name__ == "__main__":
    print(f"PLAN-055 exact Fraction checks: {verify()} checks; PASS")
