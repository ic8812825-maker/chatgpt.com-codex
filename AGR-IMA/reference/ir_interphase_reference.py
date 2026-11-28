from fractions import Fraction


def valuations(start, intervals):
    """Intervals are (signed exposure, price move, fill adjustment, cash, change in k)."""
    equity, wealth = map(Fraction, start)
    for net, move, fill, cash, delta_k in intervals:
        if Fraction(cash) < 0:
            raise ValueError("negative cash cost")
        delta = Fraction(net) * Fraction(move) + Fraction(fill) - Fraction(cash)
        equity += delta
        wealth += delta - Fraction(delta_k)
        yield equity, wealth
