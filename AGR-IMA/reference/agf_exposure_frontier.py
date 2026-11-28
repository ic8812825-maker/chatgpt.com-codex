from .agf_independent_reference import exact


def candidates(exposures, *, u, loss, cost, bound, max_f, min_a=0, min_q=0, max_q=None):
    u, loss, cost, bound, max_f, min_a, min_q = map(exact, (
        u, loss, cost, bound, max_f, min_a, min_q,
    ))
    if u < 0 or not 0 <= cost < loss or min(bound, max_f) <= 0 or min(min_a,min_q) < 0:
        raise ValueError("invalid envelope")
    if u == 0 and cost == 0:
        return  # The current state is recovered; no zero-distance F action.
    cap = None if max_q is None else exact(max_q)
    for raw in exposures:
        q = exact(raw)
        if q <= 0 or q < min_q or (cap is not None and q > cap):
            continue
        f, a, be = (u+cost)/q, (loss-cost)/q, (u+loss)/q
        if f <= max_f and a >= min_a and be < bound:
            yield q, a, f, bound-be
