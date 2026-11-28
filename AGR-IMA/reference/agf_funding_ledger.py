from .agf_independent_reference import exact


def deficit_path(initial, steps):
    """Steps contain gross loss and disjoint economic events (id, market, fill, fee)."""
    u, gross, funding = exact(initial), 0, 0
    seen = set()
    for loss, events in steps:
        loss = exact(loss)
        if loss < 0:
            raise ValueError("negative gross loss")
        gross += loss
        u += loss
        for key, market, fill, fee in events:
            fee = exact(fee)
            if not key or key in seen or fee < 0:
                raise ValueError("invalid or repeated economic event")
            seen.add(key)
            result = exact(market)+exact(fill)-fee
            funding += result
            u -= result
        yield gross, funding, u
