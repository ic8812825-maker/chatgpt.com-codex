from fractions import Fraction
from math import ceil


TICKS = tuple(Fraction(v) for v in ("0.01", "0.1", "0.5", "1", "2", "5", "10"))


def exact(value):
    if type(value) not in (int, Fraction):
        raise TypeError("expected exact integer or Fraction")
    return Fraction(value)


def strict_be(distance, tick, limit=600):
    distance, tick, limit = map(exact, (distance, tick, limit))
    if min(tick, limit) <= 0:
        raise ValueError("positive tick and limit required")
    return tick * ceil(max(0, distance) / tick) < limit


def favorable_distance(deficit, cost, net, tick):
    deficit, cost, net, tick = map(exact, (deficit, cost, net, tick))
    if min(net, tick) <= 0 or cost < 0:
        raise ValueError("invalid exposure, grid or cost")
    return tick * max(1, ceil((deficit + cost) / (net * tick)))


def pairs():
    for main in range(100, 151):
        for hedge in range(50, main):
            yield main, hedge
