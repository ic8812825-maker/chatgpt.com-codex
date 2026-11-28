from .irb_discrete_geometry import exact


def resize(old, target, *, ticket, unit_fee):
    """Signed legs keyed by immutable position identifiers; marks are unchanged."""
    ticket, unit_fee = map(exact, (ticket, unit_fee))
    if min(ticket, unit_fee) < 0:
        raise ValueError("negative operation cost")
    updates = []
    for key in sorted(old.keys() | target.keys()):
        a, b = exact(old.get(key, 0)), exact(target.get(key, 0))
        if a*b < 0 or (a and abs(b) > abs(a)):
            raise ValueError("sign changes and added units require new position identities")
        if a != b:
            updates.append((key, b-a, ticket+unit_fee*abs(b-a)))
    return tuple(updates), sum(map(exact, target.values())), sum(abs(exact(v)) for v in target.values())
