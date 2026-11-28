from .agf_independent_reference import exact


def trajectory(prices, initial_exposure, policy, fee):
    """Policy gets only the observed prefix; exposure applies to next interval."""
    points = iter(prices)
    first = next(points, None)
    if first is None:
        return
    history = [exact(first)]
    exposure, total = exact(initial_exposure), 0
    for p in points:
        previous = exposure
        exposure = exact(policy(tuple(history), previous))
        cost = exact(fee(abs(exposure-previous)))
        if cost < 0:
            raise ValueError("negative expense")
        p = exact(p)
        total += exposure*(p-history[-1])-cost
        history.append(p)
        yield exposure, total
