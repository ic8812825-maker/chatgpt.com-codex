from .agf_independent_reference import exact


def minimal_route(buy, sell, target_buy, target_sell, *, close_first=True):
    old = tuple(map(exact, (buy, sell)))
    new = tuple(map(exact, (target_buy, target_sell)))
    if min(*old, *new) < 0:
        raise ValueError("negative side amount")
    legs = [(side, b-a) for side, a, b in zip(("BUY", "SELL"), old, new) if a != b]
    if close_first:
        legs.sort(key=lambda x: x[1] > 0)
    return tuple(legs), sum(abs(v) for _, v in legs)


def add_entry(units, entry, added, fill):
    units, entry, added, fill = map(exact, (units, entry, added, fill))
    if min(units, added) < 0 or not units+added:
        raise ValueError("invalid retained lot")
    return (units*entry+added*fill)/(units+added)
