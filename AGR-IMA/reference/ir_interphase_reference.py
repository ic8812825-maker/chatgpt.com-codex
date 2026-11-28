from ._ir_exact import rational


def valuations(start, intervals):
    """Intervals are (signed exposure, price move, fill adjustment, cash, change in k)."""
    equity, wealth = map(rational, start)
    for net, move, fill, cash, delta_k in intervals:
        if rational(cash) < 0:
            raise ValueError("negative cash cost")
        delta = rational(net) * rational(move) + rational(fill) - rational(cash)
        equity += delta
        wealth += delta - rational(delta_k)
        yield equity, wealth
