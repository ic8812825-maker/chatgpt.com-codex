#!/usr/bin/env python3
"""PLAN-059B: exact Pareto-front stratification over PLAN-058 point/open strata.

Key theorem: for a fixed PLAN-058 stratum, every radius cap of a given
coordinate has the same q,p gradient. After subtracting that common affine
part, each branch is a constant four-vector with fixed endpoint flags.
Therefore branch generation, inclusion pruning, and the complete Pareto
front are constant throughout that stratum.
"""
from collections import Counter
from fractions import Fraction as F

from verification.plan051_optimizer_switch_map import parameter_cells
from verification.plan056_four_radius_pareto import (
    four_radius_pareto_frontier, joint_four_radius_pareto_frontier,
)
from verification.plan058_optimizer_stratification import (
    DEFAULT_DOMAIN, axis_strata, optimizer_signature,
)

RADII = ("q_down", "q_up", "p_down", "p_up")
CRITERIA = ("gross", "net", "ratio", "joint")


def _frac(value):
    return value if isinstance(value, F) else F(str(value))


def normalize_branch(branch, q, p):
    """Remove the common coordinate gradient from a branch's four caps.

    q_down = q + offset; q_up = -q + offset;
    p_down = p + offset; p_up = -p + offset.
    The returned offsets plus strictness flags uniquely identify the branch
    throughout one optimizer stratum.
    """
    offsets = {}
    for radius in RADII:
        cap = branch["caps"][radius]["upper_bound"]
        if radius == "q_down":
            offset = cap - q
        elif radius == "q_up":
            offset = cap + q
        elif radius == "p_down":
            offset = cap - p
        else:
            offset = cap + p
        offsets[radius] = {
            "offset": offset,
            "strict": branch["caps"][radius]["strict"],
        }
    return tuple((offsets[k]["offset"], offsets[k]["strict"]) for k in RADII)


def _frontier(q, p, cells):
    out = {
        "gross": four_radius_pareto_frontier(q, p, cells, "gross"),
        "net": four_radius_pareto_frontier(q, p, cells, "net"),
        "ratio": four_radius_pareto_frontier(q, p, cells, "ratio"),
        "joint": joint_four_radius_pareto_frontier(q, p, cells),
    }
    if any(item["status"] != "OK" for item in out.values()):
        return out
    return out


def frontier_signature(frontier, q, p):
    """Canonical exact signature; branch ordering is immaterial."""
    return tuple(
        sorted(
            tuple(normalize_branch(branch, q, p))
            for branch in frontier[name]["branches"]
        )
        for name in CRITERIA
    )


def _fraction_text(value):
    return str(value.numerator) if value.denominator == 1 else f"{value.numerator}/{value.denominator}"


def _signature_json(signature):
    return [
        [
            [{"offset": _fraction_text(offset), "strict": strict}
             for offset, strict in branch]
            for branch in criterion
        ]
        for criterion in signature
    ]


def _stratum_record(qs, ps, cells):
    q, p = qs["sample"], ps["sample"]
    opt = optimizer_signature(q, p, cells)
    frontier = _frontier(q, p, cells)
    if not opt[0]:
        assert all(frontier[k]["status"] == "NO_BASELINE_SOLUTION"
                   for k in ("gross", "net", "ratio"))
        assert frontier["joint"]["status"] == "NO_COMMON_BASELINE_SOLUTION"
        return {
            "active": False,
            "q_kind": qs["kind"], "q_lower": qs["lower"], "q_upper": qs["upper"],
            "p_kind": ps["kind"], "p_lower": ps["lower"], "p_upper": ps["upper"],
        }
    assert all(frontier[k]["status"] == "OK" for k in CRITERIA)
    signature = frontier_signature(frontier, q, p)
    return {
        "active": True,
        "q_kind": qs["kind"], "q_lower": qs["lower"], "q_upper": qs["upper"],
        "p_kind": ps["kind"], "p_lower": ps["lower"], "p_upper": ps["upper"],
        "optimizer_signature": opt,
        "frontier_signature": signature,
        "branch_counts": tuple(frontier[k]["branch_count"] for k in CRITERIA),
    }


def build_pareto_stratification(domain=DEFAULT_DOMAIN):
    """Enumerate all PLAN-058 strata and exact normalized Pareto signatures."""
    q_min, q_max, p_min, p_max, *_ = domain
    cells = parameter_cells(*domain)
    q_boundaries = sorted(
        {_frac(q_min), _frac(q_max)} |
        {c[key] for c in cells for key in ("q_low", "q_high")}
    )
    p_boundaries = sorted(
        {_frac(p_min), _frac(p_max)} |
        {c[key] for c in cells for key in ("p_low", "p_high")}
    )
    q_strata = axis_strata(q_boundaries, q_min, q_max)
    p_strata = axis_strata(p_boundaries, p_min, p_max)

    records = []
    branch_histograms = {name: Counter() for name in CRITERIA}
    unique_fronts = {name: set() for name in CRITERIA}
    combined_signatures = Counter()
    optimizer_signatures = set()
    active_count = empty_count = 0

    for qs in q_strata:
        for ps in p_strata:
            record = _stratum_record(qs, ps, cells)
            records.append(record)
            if not record["active"]:
                empty_count += 1
                continue
            active_count += 1
            optimizer_signatures.add(record["optimizer_signature"])
            combined_signatures[record["frontier_signature"]] += 1
            for index, name in enumerate(CRITERIA):
                count = record["branch_counts"][index]
                branch_histograms[name][count] += 1
                # Criterion-specific front signature is a projection of the
                # combined signature; it remains exact Fraction data.
                unique_fronts[name].add(record["frontier_signature"][index])

    return {
        "domain": tuple(map(_frac, domain)),
        "cell_count": len(cells),
        "q_boundary_count": len(q_boundaries),
        "p_boundary_count": len(p_boundaries),
        "q_stratum_count": len(q_strata),
        "p_stratum_count": len(p_strata),
        "total_strata": len(records),
        "active_strata": active_count,
        "empty_strata": empty_count,
        "distinct_optimizer_signatures": len(optimizer_signatures),
        "distinct_frontier_signatures": len(combined_signatures),
        "distinct_fronts_by_criterion": {
            name: len(unique_fronts[name]) for name in CRITERIA
        },
        "branch_count_histograms": {
            name: dict(sorted(hist.items()))
            for name, hist in branch_histograms.items()
        },
        "frontier_signature_groups": len(combined_signatures),
        "records": records,
    }


def control_stratum():
    cells = parameter_cells(*DEFAULT_DOMAIN)
    q = F("0.029")
    p = F("0.94")
    q_bounds = sorted({F("0.025"), F("0.031")} |
                      {c[k] for c in cells for k in ("q_low", "q_high")})
    p_bounds = sorted({F("0.90"), F("0.96")} |
                      {c[k] for c in cells for k in ("p_low", "p_high")})
    q_left, q_right = max(x for x in q_bounds if x < q), min(x for x in q_bounds if x > q)
    p_left, p_right = max(x for x in p_bounds if x < p), min(x for x in p_bounds if x > p)
    frontier = _frontier(q, p, cells)
    assert all(frontier[k]["status"] == "OK" for k in CRITERIA)
    return {
        "q_interval": (q_left, q_right),
        "p_interval": (p_left, p_right),
        "frontier": frontier,
        "signature": frontier_signature(frontier, q, p),
    }


def verify():
    result = build_pareto_stratification()
    assert result["cell_count"] == 32
    assert result["q_boundary_count"] == 27
    assert result["p_boundary_count"] == 31
    assert result["q_stratum_count"] == 53
    assert result["p_stratum_count"] == 61
    assert result["total_strata"] == 3233
    assert result["active_strata"] == 3099
    assert result["empty_strata"] == 134
    assert result["distinct_optimizer_signatures"] == 226
    assert result["distinct_frontier_signatures"] == 314
    assert result["distinct_fronts_by_criterion"] == {
        "gross": 31, "net": 221, "ratio": 114, "joint": 283,
    }
    assert result["branch_count_histograms"] == {
        "gross": {1: 3011, 2: 88},
        "net": {1: 2531, 2: 504, 3: 62, 4: 2},
        "ratio": {1: 2377, 2: 596, 3: 122, 4: 4},
        "joint": {1: 2571, 2: 482, 3: 44, 4: 2},
    }

    control = control_stratum()
    assert control["q_interval"] == (F(1, 35), F(141, 4850))
    assert control["p_interval"] == (F(31, 33), F(16, 17))
    assert tuple(control["frontier"][k]["branch_count"] for k in CRITERIA) == (1, 1, 1, 1)
    joint = control["frontier"]["joint"]["branches"][0]["caps"]
    assert joint["q_down"]["upper_bound"] == F(3, 7000)
    assert joint["q_up"]["upper_bound"] == F(7, 17000) and joint["q_up"]["strict"]
    assert joint["p_down"]["upper_bound"] == F(2, 175) and joint["p_down"]["strict"]
    assert joint["p_up"]["upper_bound"] == F(1, 350) and not joint["p_up"]["strict"]
    return 17


if __name__ == "__main__":
    print(f"PLAN-059B exact Pareto stratification: {verify()} checks; PASS")
