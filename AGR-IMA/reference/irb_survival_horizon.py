from functools import lru_cache

from .irb_discrete_geometry import exact
from .irb_minimum_loss import choices


def optimal_route(u, budget, tick, horizon, *, mode="C", drawdown=0, drawdown_cap=None,
                  max_f=None, require_reentry=True):
    """Exact finite nominal A route; goal keeps a feasible F entry after final A."""
    if type(horizon) is not int or horizon < 0 or mode not in ("A", "B", "C"):
        raise ValueError("invalid horizon or loss policy")
    initial, total, tick, drawdown = map(exact, (u, budget, tick, drawdown))
    if total < 0 or tick <= 0 or drawdown < 0:
        raise ValueError("invalid budget, tick or drawdown")

    def options(deficit, left, prior, *, terminal=False):
        used = deficit-initial
        if terminal:
            # Terminal F entry must obey the remaining A stress budget too.
            left = total-used
        return choices(deficit, tick, budget=left, drawdown=drawdown+used,
                       drawdown_cap=drawdown_cap, max_f=max_f, prior=prior,
                       strict_decrease=mode == "A", all_distances=mode != "C" and not terminal)

    @lru_cache(maxsize=None)
    def search(deficit, left, prior, steps):
        if steps == 0:
            if require_reentry and next(options(deficit, left, prior, terminal=True), None) is None:
                return None
            return (0, ())
        best = None
        for action in options(deficit, left, prior):
            successor = search(deficit+action.loss, left-action.loss,
                               action.loss if mode != "C" else None, steps-1)
            if successor is None:
                continue
            candidate = (action.loss+successor[0], (action, *successor[1]))
            if best is None or candidate[0] < best[0]:
                best = candidate
        return best

    if horizon * 1000 > total:
        return None
    return search(initial, total, None, horizon)


def maximum_horizon(u, budget, tick, **policy):
    budget = exact(budget)
    if budget < 0:
        raise ValueError("negative budget")
    low, high = 0, int(budget//1000)+1
    if optimal_route(u, budget, tick, 0, **policy) is None:
        return None
    while low+1 < high:
        mid = (low+high)//2
        if optimal_route(u, budget, tick, mid, **policy) is None:
            high = mid
        else:
            low = mid
    return low, optimal_route(u, budget, tick, low, **policy)


def minimum_budget(u, cap, tick, horizon, **policy):
    """Least exact budget on the loss lattice under an external budget ceiling."""
    cap, tick = map(exact, (cap, tick))
    if cap < 0 or tick <= 0:
        raise ValueError("invalid budget ceiling or tick")
    quantum = exact(1) / tick.denominator
    upper = int(cap // quantum)
    if optimal_route(u, upper*quantum, tick, horizon, **policy) is None:
        return None
    lower = -1
    while lower+1 < upper:
        middle = (lower+upper)//2
        if optimal_route(u, middle*quantum, tick, horizon, **policy) is None:
            lower = middle
        else:
            upper = middle
    return upper*quantum
