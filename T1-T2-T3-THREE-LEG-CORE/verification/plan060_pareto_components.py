#!/usr/bin/env python3
"""PLAN-060: connected-component atlas of exact PLAN-059 Pareto signatures."""
from collections import Counter, defaultdict

from verification.plan059_pareto_stratification import build_pareto_stratification


def build_component_atlas(domain=None):
    """Connect same-signature point/open strata sharing a codimension-one face."""
    result = (build_pareto_stratification() if domain is None
              else build_pareto_stratification(domain))
    q_count = 2 * result["q_boundary_count"] - 1
    p_count = 2 * result["p_boundary_count"] - 1
    records = result["records"]
    assert len(records) == q_count * p_count

    grid = {}
    signature_occurrences = defaultdict(list)
    for flat_index, record in enumerate(records):
        qi, pi = divmod(flat_index, p_count)
        signature = record.get("frontier_signature") if record["active"] else None
        grid[(qi, pi)] = signature
        if signature is not None:
            signature_occurrences[signature].append((qi, pi))

    seen = set()
    components = []
    for start, signature in grid.items():
        if signature is None or start in seen:
            continue
        stack = [start]
        seen.add(start)
        members = []
        while stack:
            current = stack.pop()
            members.append(current)
            qi, pi = current
            for neighbor in (
                (qi - 1, pi), (qi + 1, pi),
                (qi, pi - 1), (qi, pi + 1),
            ):
                if (neighbor in grid and neighbor not in seen
                        and grid[neighbor] == signature):
                    seen.add(neighbor)
                    stack.append(neighbor)

        flat_indices = [qi * p_count + pi for qi, pi in members]
        component_records = [records[i] for i in flat_indices]
        components.append({
            "signature": signature,
            "size": len(members),
            "grid_cells": tuple(sorted(members)),
            "q_index_min": min(qi for qi, _ in members),
            "q_index_max": max(qi for qi, _ in members),
            "p_index_min": min(pi for _, pi in members),
            "p_index_max": max(pi for _, pi in members),
            "q_lower": min(x["q_lower"] for x in component_records),
            "q_upper": max(x["q_upper"] for x in component_records),
            "p_lower": min(x["p_lower"] for x in component_records),
            "p_upper": max(x["p_upper"] for x in component_records),
        })

    components.sort(key=lambda x: (-x["size"], x["q_index_min"], x["p_index_min"]))
    repeated = {
        signature: locations
        for signature, locations in signature_occurrences.items()
        if len(locations) > 0
    }
    # A signature can have one connected component only if its induced grid
    # subgraph is connected. Count components per signature to verify this.
    component_counts = Counter(x["signature"] for x in components)
    repeated_component_signatures = sum(
        1 for count in component_counts.values() if count > 1
    )
    size_histogram = Counter(x["size"] for x in components)

    return {
        "total_strata": result["total_strata"],
        "active_strata": result["active_strata"],
        "empty_strata": result["empty_strata"],
        "distinct_frontier_signatures": result["distinct_frontier_signatures"],
        "component_count": len(components),
        "signatures_with_multiple_components": repeated_component_signatures,
        "component_size_histogram": dict(sorted(size_histogram.items())),
        "largest_component_size": max((x["size"] for x in components), default=0),
        "components": components,
    }


def verify():
    result = build_component_atlas()
    assert result["total_strata"] == 3233
    assert result["active_strata"] == 3099
    assert result["empty_strata"] == 134
    assert result["distinct_frontier_signatures"] == 314
    assert result["component_count"] == 314
    assert result["signatures_with_multiple_components"] == 0
    assert result["largest_component_size"] == 78
    assert sum(
        size * count
        for size, count in result["component_size_histogram"].items()
    ) == 3099
    assert result["component_size_histogram"] == {
        1: 6, 2: 39, 3: 3, 4: 24, 5: 6, 6: 102, 8: 38,
        10: 28, 12: 22, 14: 1, 16: 9, 18: 3, 20: 6,
        22: 1, 24: 3, 28: 1, 30: 2, 32: 3, 34: 1,
        36: 3, 42: 6, 48: 2, 50: 1, 56: 1, 66: 1,
        70: 1, 78: 1,
    }
    return 9


if __name__ == "__main__":
    print(f"PLAN-060 exact Pareto components: {verify()} checks; PASS")
