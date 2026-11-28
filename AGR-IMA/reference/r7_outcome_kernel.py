from dataclasses import dataclass
from fractions import Fraction


def exact(x):
    if type(x) not in (int, Fraction):
        raise TypeError("exact rational data required")
    return Fraction(x)


@dataclass(frozen=True)
class Reset:
    u: Fraction
    budget: Fraction
    prior: Fraction | None = None

    def __post_init__(self):
        for name in ("u", "budget"):
            object.__setattr__(self, name, exact(getattr(self,name)))
        if self.prior is not None:
            object.__setattr__(self, "prior", exact(self.prior))
        if self.budget < 0 or (self.prior is not None and self.prior <= 0):
            raise ValueError("invalid budget or prior")


def reset_transition(state, q, adverse, favorable, d, bound, *, outcomes=("A","F")):
    q,a,f,d,B = map(exact,(q,adverse,favorable,d,bound))
    branches = tuple(dict.fromkeys(outcomes))
    if state.u <= 0 or not branches or not set(branches) <= {"A","F"}:
        raise ValueError("inactive state or missing reachable outcomes")
    if min(q,a,B) <= 0 or d < 0 or f <= d:
        raise ValueError("invalid reset action")
    loss, gain = q*(a+d), q*(f-d)
    if loss > state.budget or state.u+loss >= B*q or (
        state.prior is not None and loss >= state.prior
    ):
        raise ValueError("risk or strict guard")
    result = {
        "A": Reset(state.u+loss,state.budget-loss,loss),
        "F": Reset(state.u-gain,state.budget,state.prior),
    }
    return tuple((branch,result[branch]) for branch in branches)


def audit_levels(safe, terminal, graph, depth):
    """Finite action graph: graph[state][action] is a tuple of reachable successors."""
    if type(depth) is not int or depth < 0:
        raise ValueError("invalid horizon")
    safe = frozenset(safe)
    terminal = safe & frozenset(terminal)
    rest = safe-terminal
    active = {}
    for state in rest:
        active[state] = tuple(frozenset(v) for v in graph.get(state, {}).values() if v)
    survival, possible, guaranteed = safe, terminal, terminal
    for _ in range(depth):
        survival = terminal | frozenset(s for s in rest if any(o <= survival for o in active[s]))
        possible = terminal | frozenset(
            s for s in rest if any(o <= safe and o & possible for o in active[s])
        )
        guaranteed = terminal | frozenset(s for s in rest if any(o <= guaranteed for o in active[s]))
    continuation = frozenset(s for s in rest if any(o <= safe for o in active[s]))
    return {
        "SAFE_FOR_N": survival, "RECOVERED": terminal,
        "EXISTS_RECOVERY_PATH": possible, "FOR_ALL_OUTCOMES": guaranteed,
        "HAS_ACTIVE_CONTINUATION": continuation, "NO_VALID_ACTION": rest-continuation,
    }
