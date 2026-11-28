from dataclasses import dataclass
from math import ceil

from .irb_discrete_geometry import exact, favorable_distance, pairs, strict_be


@dataclass(frozen=True)
class Choice:
    main: int
    hedge: int
    adverse: object
    favorable: object
    cost: int
    loss: object
    gain: object


def choices(u, tick, *, budget, drawdown=0, drawdown_cap=None, prior=None,
            strict_decrease=False, max_f=None, be="aggregate", grid=True,
            all_distances=False):
    u, tick, budget, drawdown = map(exact, (u, tick, budget, drawdown))
    if tick <= 0 or budget < 0 or drawdown < 0 or be not in ("none", "own", "aggregate"):
        raise ValueError("invalid state or BE policy")
    capacity = budget if drawdown_cap is None else min(budget, exact(drawdown_cap)-drawdown)
    if prior is not None:
        capacity = min(capacity, exact(prior))
    if capacity <= 0:
        return
    for m, h in pairs():
        q, cost = m-h, 4*(m+h)+400
        f = favorable_distance(u, cost, q, tick)
        if max_f is not None and f > exact(max_f):
            continue
        last = int((capacity-cost)//(q*tick))
        if not all_distances:
            last = min(last, 1)
        for k in range(1, last+1):
            adverse = k*tick
            loss = cost+q*adverse
            if strict_decrease and prior is not None and loss >= prior:
                break
            own = adverse+exact(cost)/q
            aggregate = adverse+(u+cost)/q
            check = (lambda v: strict_be(v, tick)) if grid else (lambda v: v < 600)
            if be != "none" and (not check(own) or (be == "aggregate" and not check(aggregate))):
                break
            yield Choice(m, h, adverse, f, cost, loss, q*f-cost)


def minimum_loss(u, tick, **constraints):
    return min(choices(u, tick, **constraints),
               key=lambda a: (a.loss, a.cost, a.favorable, a.main, a.hedge), default=None)


def breakpoints(tick, *, grid=True):
    """Active cheapest-choice changes; limit is inclusive for grid BE."""
    tick = exact(tick)
    if tick <= 0:
        raise ValueError("positive tick required")
    cap = (ceil(600/tick)-1)*tick if grid else 600
    rows = []
    for m, h in pairs():
        q, c = m-h, 4*(m+h)+400
        own = tick+exact(c)/q
        if (strict_be(own, tick) if grid else own < cap):
            rows.append((c+q*tick, q*(cap-tick)-c, m, h))
    last = None
    for loss, boundary, m, h in sorted(rows):
        if last is None or boundary > last:
            yield boundary, m, h, loss
            last = boundary
