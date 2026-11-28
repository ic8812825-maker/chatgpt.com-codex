from dataclasses import dataclass
from fractions import Fraction

from ._ir_exact import rational


def levels(safe, actions, successors, depth):
    """Finite-state active viability, no stop action and no empty outcome set."""
    if type(depth) is not int or depth < 0:
        raise ValueError("expected a nonnegative integer depth")
    safe = frozenset(safe)
    level = safe
    yield level
    for _ in range(depth):
        previous = level
        level = frozenset(state for state in safe if any(
            (outcomes := tuple(successors(state, action))) and set(outcomes) <= previous
            for action in actions(state)
        ))
        yield level


def recovery_levels(safe, terminal, actions, successors, depth, *, guaranteed):
    if type(depth) is not int or depth < 0:
        raise ValueError("expected a nonnegative integer depth")
    safe = frozenset(safe)
    terminal = frozenset(terminal) & safe
    level = terminal
    yield level
    for _ in range(depth):
        previous = level

        def reaches(state, action):
            outcomes = tuple(successors(state, action))
            if not outcomes or not set(outcomes) <= safe:
                return False
            return (all if guaranteed else any)(x in previous for x in outcomes)

        level = terminal | frozenset(state for state in safe if any(
            reaches(state, action) for action in actions(state)
        ))
        yield level


@dataclass(frozen=True)
class RecoveryAction:
    cost: Fraction
    adverse_distance: Fraction
    favorable_distance: Fraction
    loss: Fraction
    gain: Fraction


def summable_action(deficit, remaining, *, q=100, ratio=Fraction(1, 2),
                    cost_share=Fraction(1, 2), be_limit=600):
    """Exact counterfactual action from observed U and remaining risk."""
    u, budget, q, ratio, share, bound = map(
        rational, (deficit, remaining, q, ratio, cost_share, be_limit),
    )
    if u < 0 or min(budget, q, bound) <= 0 or not 0 < ratio < 1 or not 0 < share < 1:
        raise ValueError("state or schedule outside certificate")
    if u + budget > bound * q:
        raise ValueError("strict BE envelope would be exhausted")
    loss = (1 - ratio) * budget
    cost = share * loss
    return RecoveryAction(cost, (loss-cost)/q, (u+cost)/q, loss, u)
