from dataclasses import replace

from .irb_discrete_geometry import exact
from .irb_minimum_loss import choices


def objective_frontier(u, tick, *, budget, reach=lambda action: True, continuation=None,
                       enumerate_f=False, **policy):
    """Compare the full grid; continuation supplies a separately certified horizon."""
    tick = exact(tick)
    max_f = policy.get("max_f")
    if enumerate_f and max_f is None:
        raise ValueError("finite F cap required to enumerate favorable thresholds")

    def candidates():
        for action in choices(u, tick, budget=budget, all_distances=True, **policy):
            if not enumerate_f:
                yield action
            else:
                net = action.main-action.hedge
                distance = action.favorable
                while distance <= exact(max_f):
                    yield replace(action, favorable=distance, gain=net*distance-action.cost)
                    distance += tick

    frontier = {}
    for a in candidates():
        if not reach(a):
            continue
        score = (a.loss, a.cost, a.main+a.hedge, a.favorable, -a.gain)
        if continuation is not None:
            score += (-continuation(a),)
        if any(k != score and all(x <= y for x, y in zip(k, score)) for k in frontier):
            continue
        for key in tuple(frontier):
            if key != score and all(x <= y for x, y in zip(score, key)):
                del frontier[key]
        frontier.setdefault(score, []).append(a)
    return tuple(a for key in sorted(frontier) for a in frontier[key])
