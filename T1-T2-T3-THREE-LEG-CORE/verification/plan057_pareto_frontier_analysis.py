#!/usr/bin/env python3
"""PLAN-057 exact numerical audit and compact reporting for PLAN-056."""
from fractions import Fraction as F

from verification.plan051_optimizer_switch_map import parameter_cells
from verification.plan055_four_radius_robustness import RADII
from verification.plan056_four_radius_pareto import (
    four_radius_pareto_frontier,
    joint_four_radius_pareto_frontier,
)

DEFAULT_DOMAIN = ("0.025", "0.031", "0.90", "0.96", "1.38", "2.82", "47")
CRITERIA = ("gross", "net", "ratio")


def _cap_signature(branch):
    return tuple(
        (name, branch["caps"][name]["upper_bound"], branch["caps"][name]["strict"])
        for name in RADII
    )


def _branch_summaries(result):
    return [
        {
            "branch": item["branch"],
            "caps": {
                name: {
                    "upper_bound": item["caps"][name]["upper_bound"],
                    "strict": item["caps"][name]["strict"],
                }
                for name in RADII
            },
        }
        for item in result.get("branches", [])
    ]


def analyze_point(q, p, cells):
    """Return exact frontier counts, blockers and caps at one rational point."""
    individual = {}
    for criterion in CRITERIA:
        result = four_radius_pareto_frontier(q, p, cells, criterion)
        individual[criterion] = {
            "status": result["status"],
            "winner_count": len(result.get("baseline_winners", [])),
            "blocker_count": len(result.get("blocker_disjunctions", [])),
            "branch_count": result.get("branch_count", 0),
            "branches": _branch_summaries(result),
        }
    joint = joint_four_radius_pareto_frontier(q, p, cells)
    return {
        "q": F(str(q)),
        "p": F(str(p)),
        "active_cell_count": len([
            c for c in cells
            if c["q_low"] <= F(str(q)) <= c["q_high"]
            and (
                c["p_low"] < F(str(p))
                or (c["p_low_inclusive"] and c["p_low"] == F(str(p)))
            )
            and F(str(p)) <= c["p_high"]
        ]),
        "criteria": individual,
        "joint": {
            "status": joint["status"],
            "branch_count": joint.get("branch_count", 0),
            "branches": _branch_summaries(joint),
        },
    }


def control_analysis():
    cells = parameter_cells(*DEFAULT_DOMAIN)
    return {
        "domain": DEFAULT_DOMAIN,
        "cell_count": len(cells),
        "control": analyze_point("0.029", "0.94", cells),
        "edge": analyze_point("0.03", "0.95", cells),
        "tradeoff": analyze_point("0.025", "0.95", cells),
    }


def sample_grid_analysis():
    """A deliberately small exact grid; not a continuous-domain claim."""
    cells = parameter_cells(*DEFAULT_DOMAIN)
    points = (
        ("0.025", "0.95"),
        ("0.028", "0.94"),
        ("0.029", "0.94"),
        ("0.0295", "0.94"),
        ("0.030", "0.950"),
        ("0.030", "0.949"),
        ("0.028", "0.93"),
        ("0.027", "0.92"),
    )
    rows = []
    for q, p in points:
        result = analyze_point(q, p, cells)
        rows.append({
            "q": F(q),
            "p": F(p),
            "active_cells": result["active_cell_count"],
            "gross_branches": result["criteria"]["gross"]["branch_count"],
            "net_branches": result["criteria"]["net"]["branch_count"],
            "ratio_branches": result["criteria"]["ratio"]["branch_count"],
            "joint_branches": result["joint"]["branch_count"],
        })
    return rows


def verify():
    cells = parameter_cells(*DEFAULT_DOMAIN)
    assert len(cells) == 32

    control = analyze_point("0.029", "0.94", cells)
    assert control["active_cell_count"] == 6
    expected_blockers = {"gross": 5, "net": 26, "ratio": 26}
    expected_branches = {"gross": 1, "net": 1, "ratio": 1}
    for criterion in CRITERIA:
        assert control["criteria"][criterion]["status"] == "OK"
        assert control["criteria"][criterion]["blocker_count"] == expected_blockers[criterion]
        assert control["criteria"][criterion]["branch_count"] == expected_branches[criterion]
    assert control["joint"]["status"] == "OK"
    assert control["joint"]["branch_count"] == 1

    # The strict q-up blocker (34,32) is shared by all three criteria.
    gross = four_radius_pareto_frontier("0.029", "0.94", cells, "gross")
    branch = gross["branches"][0]
    assert branch["caps"]["q_up"]["upper_bound"] == F(7, 17000)
    assert branch["caps"]["q_up"]["strict"] is True

    # Net and ratio acquire the stricter p-down cap from blocker (42,39).
    for criterion in ("net", "ratio"):
        result = four_radius_pareto_frontier("0.029", "0.94", cells, criterion)
        b = result["branches"][0]
        assert b["caps"]["p_down"]["upper_bound"] == F(2, 175)
        assert b["caps"]["p_down"]["strict"] is True

    edge = analyze_point("0.03", "0.95", cells)
    assert edge["active_cell_count"] == 1
    assert edge["joint"]["branch_count"] == 1
    edge_caps = edge["joint"]["branches"][0]["caps"]
    assert edge_caps["q_up"]["upper_bound"] == 0
    assert edge_caps["p_up"]["upper_bound"] == 0
    assert edge_caps["q_down"]["upper_bound"] > 0
    assert edge_caps["p_down"]["upper_bound"] > 0

    tradeoff = analyze_point("0.025", "0.95", cells)
    assert tradeoff["joint"]["branch_count"] == 2
    signatures = [
        tuple((b["caps"][k]["upper_bound"], b["caps"][k]["strict"]) for k in RADII)
        for b in tradeoff["joint"]["branches"]
    ]
    assert len(set(signatures)) == 2

    expected_grid = [
        (2, 2, 2, 2), (1, 2, 2, 2), (1, 1, 1, 1), (2, 1, 2, 1),
        (1, 1, 1, 1), (1, 1, 1, 1), (1, 1, 1, 1), (1, 2, 3, 1),
    ]
    actual_grid = [
        (r["gross_branches"], r["net_branches"], r["ratio_branches"], r["joint_branches"])
        for r in sample_grid_analysis()
    ]
    assert actual_grid == expected_grid
    return 12


if __name__ == "__main__":
    print(f"PLAN-057 exact Fraction checks: {verify()} checks; PASS")
