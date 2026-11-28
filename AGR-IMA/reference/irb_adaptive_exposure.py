from .irb_minimum_loss import choices


def objective_frontier(u, tick, *, budget, reach=lambda action: True, continuation=None, **policy):
    """Compare the full grid; continuation supplies a separately certified horizon."""
    frontier = {}
    for a in choices(u, tick, budget=budget, all_distances=True, **policy):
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
