from ._ir_exact import rational

ADVERSE = (1, 2, 5, 10, 20, 25, 50, 75, 100, 150, 200, 250, 300, 450, 600)
FAVORABLE = (25, 50, 100, 150, 200, 300, 450, 599, 600, 900, 1200, 1800, 2400, 4800, 9600)


def cheapest_pairs():
    for q in range(1, 101):
        hedge = max(50, 100 - q)
        yield hedge + q, hedge


def nominal_rows(*, full=False):
    pairs = ((m, h) for m in range(100, 151) for h in range(50, m)) if full else cheapest_pairs()
    for main, hedge in pairs:
        q = main - hedge
        cost = 4 * (main + hedge) + 400
        for adverse in ADVERSE:
            for favorable in FAVORABLE:
                yield (main, hedge, adverse, favorable, cost,
                       cost + q * adverse, q * favorable - cost)


def first_passage(prices, anchor, direction, adverse, favorable):
    """First observed threshold; caller supplies path observations."""
    anchor, adverse, favorable = map(rational, (anchor, adverse, favorable))
    if type(direction) is not int or direction not in (-1, 1) or adverse <= 0 or favorable <= 0:
        raise ValueError("invalid threshold geometry")
    for price in prices:
        move = direction * (rational(price) - anchor)
        if move <= -adverse:
            return "A"
        if move >= favorable:
            return "F"
    return None
