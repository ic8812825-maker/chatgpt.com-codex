"""Corrective finite graph API. Historical R7 remains unchanged."""
from types import MappingProxyType
from .r7_outcome_kernel import audit_levels as _audit
from .r7_graph_optimizer import policy_frontier as _frontier, Edge

def freeze_graph(graph, *, weighted=False):
    """Materialize each declared action once; reject empty actions by omission.
    Completeness of declared outcomes remains an external assumption.
    """
    frozen = {}
    seen = {}
    for state, actions in graph.items():
        row = {}
        for action, outcomes in actions.items():
            iterator = iter(outcomes)
            if iterator is outcomes:
                key = id(outcomes)
                if key in seen:
                    raise ValueError("shared one-shot outcome iterator")
                seen[key] = outcomes
            values = tuple(iterator)
            if not values:
                continue
            if weighted and any(type(e) is not Edge for e in values):
                raise TypeError("Edge required")
            row[action] = values
        frozen[state] = MappingProxyType(row)
    return MappingProxyType(frozen)

def audit_levels(safe, terminal, graph, depth):
    return _audit(safe, terminal, freeze_graph(graph), depth)

def policy_frontier(safe, terminals, graph, root, horizon, *, finish=False, limit=100000):
    return _frontier(safe, terminals, freeze_graph(graph, weighted=True),
                     root, horizon, finish=finish, limit=limit)
