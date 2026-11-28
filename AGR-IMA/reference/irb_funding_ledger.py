from .irb_discrete_geometry import exact


def prefix_deficits(initial, steps):
    """Each step is (gross adverse loss, additional disjoint realized economic events)."""
    deficit, gross = exact(initial), 0
    used = set()
    for loss, additions in steps:
        loss = exact(loss)
        if loss < 0:
            raise ValueError("negative gross loss")
        net_addition = 0
        for key, market, fill, fees in additions:
            fees = exact(fees)
            if not key or key in used or fees < 0:
                raise ValueError("invalid or repeated funding event")
            used.add(key)
            net_addition += exact(market)+exact(fill)-fees
        gross += loss
        deficit += loss-net_addition
        yield gross, deficit
