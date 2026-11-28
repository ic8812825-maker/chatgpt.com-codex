from dataclasses import dataclass

from .irb_discrete_geometry import exact


@dataclass(frozen=True)
class Hit:
    branch: str
    boundary: object
    observed: object


def hit(prices, anchor, side, adverse, favorable):
    anchor, adverse, favorable = map(exact, (anchor, adverse, favorable))
    if type(side) is not int or side not in (-1, 1) or min(adverse, favorable) <= 0:
        raise ValueError("invalid geometry")
    for p in prices:
        p = exact(p)
        x = side*(p-anchor)
        if x <= -adverse:
            return Hit("A", anchor-side*adverse, p)
        if x >= favorable:
            return Hit("F", anchor+side*favorable, p)
    return None


def reachable(anchor, side, adverse, favorable, low, high):
    """Continuous paths confined to a fixed closed corridor."""
    a, da, df, lo, hi = map(exact, (anchor, adverse, favorable, low, high))
    if not lo <= a <= hi or type(side) is not int or side not in (-1, 1) or min(da, df) <= 0:
        raise ValueError("invalid corridor")
    return tuple(tag for tag, x in (("A", a-side*da), ("F", a+side*df)) if lo <= x <= hi)


def after_adverse(result, side):
    if result.branch != "A" or type(side) is not int or side not in (-1, 1):
        raise ValueError("expected adverse hit and direction")
    return result.observed, -side
