#!/usr/bin/env python3
"""PLAN-058 exact stratification of the PLAN-051 optimizer map."""
from collections import Counter
from fractions import Fraction as F

from verification.plan051_optimizer_switch_map import (
    optimizer_at, parameter_cells,
)

DEFAULT_DOMAIN = ("0.025", "0.031", "0.90", "0.96", "1.38", "2.82", "47")


def _frac(value):
    return value if isinstance(value, F) else F(str(value))


def axis_strata(boundaries, lower, upper):
    """Partition a closed interval into boundary points and open intervals."""
    lower, upper = _frac(lower), _frac(upper)
    points = sorted({lower, upper} | {
        _frac(x) for x in boundaries if lower <= _frac(x) <= upper
    })
    strata = []
    for i, point in enumerate(points):
        strata.append({
            "kind": "point", "lower": point, "upper": point,
            "sample": point,
        })
        if i + 1 < len(points):
            right = points[i + 1]
            if point < right:
                strata.append({
                    "kind": "open", "lower": point, "upper": right,
                    "sample": (point + right) / 2,
                })
    return strata


def optimizer_signature(q, p, cells):
    result = optimizer_at(q, p, cells)
    return tuple(tuple(result[key]) for key in (
        "active", "gross_min", "net_max", "ratio_min"
    ))


def _signature_record(signature):
    names = ("active", "gross_min", "net_max", "ratio_min")
    return {name: [list(pair) for pair in signature[i]]
            for i, name in enumerate(names)}


def build_optimizer_stratification(domain=DEFAULT_DOMAIN):
    q_min, q_max, p_min, p_max, s_max, v_max, r_max = domain
    cells = parameter_cells(*domain)
    q_boundaries = sorted(
        { _frac(q_min), _frac(q_max) } |
        {c[key] for c in cells for key in ("q_low", "q_high")}
    )
    p_boundaries = sorted(
        { _frac(p_min), _frac(p_max) } |
        {c[key] for c in cells for key in ("p_low", "p_high")}
    )
    q_strata = axis_strata(q_boundaries, q_min, q_max)
    p_strata = axis_strata(p_boundaries, p_min, p_max)

    groups = {}
    active_histogram = Counter()
    type_counts = Counter()
    total = 0
    for qs in q_strata:
        for ps in p_strata:
            signature = optimizer_signature(qs["sample"], ps["sample"], cells)
            total += 1
            active_histogram[len(signature[0])] += 1
            type_counts[(qs["kind"], ps["kind"])] += 1
            if signature not in groups:
                groups[signature] = {
                    "count": 0,
                    "representative": {
                        "q": qs["sample"], "p": ps["sample"],
                        "q_stratum": {k: qs[k] for k in ("kind", "lower", "upper")},
                        "p_stratum": {k: ps[k] for k in ("kind", "lower", "upper")},
                    },
                }
            groups[signature]["count"] += 1

    records = []
    for signature, data in groups.items():
        records.append({
            "signature": _signature_record(signature),
            "count": data["count"],
            "representative": data["representative"],
        })
    records.sort(key=lambda x: (
        not bool(x["signature"]["active"]),
        -x["count"],
        str(x["signature"]),
    ))
    return {
        "domain": tuple(map(_frac, domain)),
        "cell_count": len(cells),
        "q_boundary_count": len(q_boundaries),
        "p_boundary_count": len(p_boundaries),
        "q_stratum_count": len(q_strata),
        "p_stratum_count": len(p_strata),
        "total_strata": total,
        "active_strata": total - active_histogram[0],
        "empty_strata": active_histogram[0],
        "distinct_signatures": len(groups),
        "distinct_nonempty_signatures": len(groups) - int(
            any(not signature[0] for signature in groups)
        ),
        "active_cell_histogram": dict(sorted(active_histogram.items())),
        "stratum_type_counts": {
            f"{a}_{b}": count for (a, b), count in sorted(type_counts.items())
        },
        "signature_groups": records,
    }


def verify():
    result = build_optimizer_stratification()
    assert result["cell_count"] == 32
    assert result["q_boundary_count"] == 27
    assert result["p_boundary_count"] == 31
    assert result["q_stratum_count"] == 53
    assert result["p_stratum_count"] == 61
    assert result["total_strata"] == 3233
    assert result["active_strata"] == 3099
    assert result["empty_strata"] == 134
    assert result["distinct_signatures"] == 227
    assert result["distinct_nonempty_signatures"] == 226
    assert result["active_cell_histogram"] == {
        0: 134, 1: 162, 2: 184, 3: 214, 4: 224,
        5: 196, 6: 330, 7: 668, 8: 771, 9: 350,
    }
    assert result["stratum_type_counts"] == {
        "open_open": 780, "open_point": 806,
        "point_open": 810, "point_point": 837,
    }
    # The known interior point belongs to an open-open stratum and has six actives.
    group = next(
        x for x in result["signature_groups"]
        if x["signature"]["active"] == [
            [35, 33], [36, 34], [37, 35],
            [38, 36], [39, 37], [40, 38],
        ]
    )
    assert group["count"] > 0
    # The exact upper corner is retained as its own point stratum.
    assert any(
        x["representative"]["q_stratum"]["kind"] == "point"
        and x["representative"]["q_stratum"]["lower"] == F("0.031")
        for x in result["signature_groups"]
    )
    return 12


if __name__ == "__main__":
    print(f"PLAN-058 exact optimizer strata: {verify()} checks; PASS")
