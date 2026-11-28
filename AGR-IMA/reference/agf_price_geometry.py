from .agf_independent_reference import exact


def boundaries(anchor, side, adverse, favorable):
    p, a, f = map(exact, (anchor, adverse, favorable))
    if type(side) is not int or side not in (-1, 1) or min(a, f) <= 0:
        raise ValueError("invalid first-passage geometry")
    return p-side*a, p+side*f


def adverse_anchors(start, side, steps, *, reverse=True):
    p = exact(start)
    for distance in steps:
        p, _ = boundaries(p, side, distance, 1)
        yield p, side
        if reverse:
            side = -side
