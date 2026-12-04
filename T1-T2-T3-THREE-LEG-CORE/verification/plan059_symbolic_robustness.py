#!/usr/bin/env python3
"""PLAN-059A: exact affine compilation of four-radius robustness constraints.

This module does not claim to enumerate the parameter-plane Pareto arrangement.
It converts PLAN-055 winner caps and blocker disjunctions at a fixed optimizer
stratum into exact affine functions of (q,p), retaining endpoint semantics.
"""
from fractions import Fraction as F

from verification.plan051_optimizer_switch_map import parameter_cells
from verification.plan055_four_radius_robustness import (
    RADII, four_radius_constraint_system,
)

DEFAULT_DOMAIN = ("0.025", "0.031", "0.90", "0.96", "1.38", "2.82", "47")

# An affine expression is stored as (a, b, c), meaning a*q + b*p + c.
SEPARATION_AFFINES = {
    "box_right_before_closed_q_cell": (-1, 0, "q_low"),
    "box_left_after_closed_q_cell": (1, 0, "neg_q_high"),
    "box_below_p_cell": (0, -1, "p_low"),
    "box_above_closed_p_cell": (0, 1, "neg_p_high"),
}


def frac(value):
    return value if isinstance(value, F) else F(str(value))


def affine_value(expr, q, p):
    a, b, c = expr
    return F(a) * frac(q) + F(b) * frac(p) + F(c)


def _winner_affines(cell):
    n, d = cell["n"], cell["d"]
    return {
        "q_down": {
            "cell": (n, d), "affine": (1, 0, -cell["q_low"]),
            "strict": False, "source": "winner_q_low",
        },
        "q_up": {
            "cell": (n, d), "affine": (-1, 0, cell["q_high"]),
            "strict": False, "source": "winner_q_high",
        },
        "p_down": {
            "cell": (n, d), "affine": (0, 1, -cell["p_low"]),
            "strict": not cell["p_low_inclusive"],
            "source": "winner_p_low",
        },
        "p_up": {
            "cell": (n, d), "affine": (0, -1, cell["p_high"]),
            "strict": False, "source": "winner_p_high",
        },
    }


def _choice_affine(choice, cell):
    kind = choice["separation"]
    a, b, key = SEPARATION_AFFINES[kind]
    if key == "q_low":
        c = cell["q_low"]
    elif key == "neg_q_high":
        c = -cell["q_high"]
    elif key == "p_low":
        c = cell["p_low"]
    else:
        c = -cell["p_high"]
    return {
        "cell": tuple(choice.get("cell", (cell["n"], cell["d"]))),
        "radius": choice["radius"],
        "affine": (a, b, c),
        "strict": choice["strict"],
        "separation": kind,
    }


def compile_criterion(q, p, cells, criterion):
    """Compile one PLAN-055 system into affine candidate caps and blockers."""
    system = four_radius_constraint_system(q, p, cells, criterion)
    if system["status"] != "OK":
        return {"status": system["status"], "criterion": criterion}

    by_id = {(c["n"], c["d"]): c for c in cells}
    winners = [
        _winner_affines(by_id[tuple(pair)])
        for pair in system["baseline_winners"]
    ]
    blockers = []
    for group in system["blocker_disjunctions"]:
        cell_id = tuple(group["cell"])
        cell = by_id[cell_id]
        blockers.append({
            "cell": cell_id,
            "choices": [_choice_affine(choice, cell)
                        for choice in group["at_least_one"]],
        })

    # Affine winner candidates must dominate the reduced numeric minimum;
    # each blocker alternative must reproduce its numeric bound exactly.
    for winner in winners:
        for radius, candidate in winner.items():
            numeric = system["winner_containment_caps"][radius]
            assert affine_value(candidate["affine"], q, p) >= numeric["upper_bound"]
    for group in blockers:
        for choice in group["choices"]:
            original = next(
                item for item in system["blocker_disjunctions"]
                if tuple(item["cell"]) == group["cell"]
            )
            source = next(
                item for item in original["at_least_one"]
                if item["separation"] == choice["separation"]
                and item["radius"] == choice["radius"]
            )
            assert affine_value(choice["affine"], q, p) == source["upper_bound"]

    return {
        "status": "OK",
        "criterion": criterion,
        "baseline_winners": system["baseline_winners"],
        "winner_affine_candidates": winners,
        "blocker_affine_disjunctions": blockers,
        "blocker_count": len(blockers),
        "choice_count": sum(len(x["choices"]) for x in blockers),
    }


def compile_symbolic_constraint_system(q, p, cells):
    """Compile Gross, Net and ratio systems separately and jointly."""
    criteria = {
        name: compile_criterion(q, p, cells, name)
        for name in ("gross", "net", "ratio")
    }
    if any(item["status"] != "OK" for item in criteria.values()):
        return {"status": "NO_BASELINE_SOLUTION", "criteria": criteria}
    return {
        "status": "OK",
        "point": (frac(q), frac(p)),
        "criteria": criteria,
        "joint_blocker_disjunctions": {
            name: item["blocker_affine_disjunctions"]
            for name, item in criteria.items()
        },
        "scope": (
            "Exact affine constraints at the supplied point/optimizer stratum; "
            "Pareto branch enumeration and its full (q,p) arrangement are not "
            "performed by this compiler."
        ),
    }


def control_point_summary():
    cells = parameter_cells(*DEFAULT_DOMAIN)
    compiled = compile_symbolic_constraint_system("0.029", "0.94", cells)
    assert compiled["status"] == "OK"
    expected = {"gross": (5, 8), "net": (26, 40), "ratio": (26, 40)}
    for name, (blockers, choices) in expected.items():
        item = compiled["criteria"][name]
        assert item["blocker_count"] == blockers
        assert item["choice_count"] == choices
    return compiled


def verify():
    cells = parameter_cells(*DEFAULT_DOMAIN)
    result = control_point_summary()
    assert len(cells) == 32
    assert result["criteria"]["gross"]["baseline_winners"] == [(35, 33)]
    assert result["criteria"]["net"]["baseline_winners"] == [
        (35, 33), (36, 34), (37, 35),
        (38, 36), (39, 37), (40, 38),
    ]
    # The nearest q-up blocker is (34,32): 1/34 - q.
    gross = result["criteria"]["gross"]
    blocker = next(x for x in gross["blocker_affine_disjunctions"]
                   if x["cell"] == (34, 32))
    assert blocker["choices"] == [{
        "cell": (34, 32), "radius": "q_up",
        "affine": (-1, 0, F(1, 34)), "strict": True,
        "separation": "box_right_before_closed_q_cell",
    }]
    assert affine_value(blocker["choices"][0]["affine"], F(".029"), F(".94")) == F(7, 17000)

    # Every compiled candidate reproduces its exact PLAN-055 cap at the point.
    for criterion in ("gross", "net", "ratio"):
        item = result["criteria"][criterion]
        assert item["status"] == "OK"
        for group in item["blocker_affine_disjunctions"]:
            assert group["choices"]
    return 8


if __name__ == "__main__":
    print(f"PLAN-059A exact affine compilation: {verify()} checks; PASS")
