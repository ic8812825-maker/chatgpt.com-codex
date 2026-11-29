"""Backward induction on declared finite information states and outcomes."""
from dataclasses import dataclass


@dataclass(frozen=True)
class Verdict:
    value: tuple
    policy: tuple


def solve(states, actions, payoff, horizon):
    """State -> action -> observed successor keys.

    The caller supplies all admissible price and execution outcomes. Missing
    successors are rejected. Every state needs a terminal payoff and an
    action (an absorbing self-loop represents an explicit failure state).
    Lexicographic payoff components and their orientation belong to the caller.
    """
    if type(horizon) is not int or horizon < 0:
        raise ValueError("invalid horizon")
    domain = tuple(states)
    if not domain or len(set(domain)) != len(domain):
        raise ValueError("nonempty unique state domain required")
    graph = {}
    allowed = set(domain)
    for state in domain:
        edges = tuple((action, tuple(outcomes)) for action, outcomes in actions[state].items())
        if not edges or any(not outcomes or not set(outcomes) <= allowed for _, outcomes in edges):
            raise ValueError("all actions need declared outcomes in the domain")
        graph[state] = edges
    values = {state: tuple(payoff[state]) for state in domain}
    if len({len(value) for value in values.values()}) != 1:
        raise ValueError("payoff dimensions differ")
    policy = []
    for _ in range(horizon):
        layer = {}
        next_values = {}
        for state in domain:
            scored = (
                (min(values[outcome] for outcome in outcomes), action)
                for action, outcomes in graph[state]
            )
            value, action = max(scored, key=lambda pair: pair[0])
            next_values[state], layer[state] = value, action
        values = next_values
        policy.append(layer)
    return {state: Verdict(values[state], tuple(policy)) for state in domain}
