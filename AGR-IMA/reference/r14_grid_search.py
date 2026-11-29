"""Joint mark and lot enumeration from a confirmed anchor in an exact grid."""
from .r14_journal import Event, grid_be_pass, project
from .r14_money import adverse_envelope
from .r14_routes import reversal_routes


def trigger_zone(policy, anchor, observed):
    """Classify a mark without inventing an execution at a skipped price."""
    distance = abs(observed - anchor)
    if policy not in ("G1", "G2", "G3"):
        raise ValueError("unknown geometry")
    if distance > 300:
        return "GAP_OUTSIDE"
    if distance == 300:
        return "BOUNDARY"
    return "INTERIOR" if distance else "ANCHOR"


def candidate_reversals(terms, state, sources, *, policy, peak, gross_cap,
                        net_cap, drawdown_cap, max_events, adverse_distance=0):
    """Enumerate known-mark routes on both monotone paths from this anchor.

    Candidate levels are evaluated with routes and constraints together.
    Consumers must compare price outcomes causally before certifying a policy.
    """
    if 300 % terms.tick:
        raise ValueError("300 must be on grid for exact-boundary comparison")
    if adverse_distance < 0:
        raise ValueError("negative adverse distance")
    anchor = state.ledger.mark
    count = int(300 // terms.tick)
    offsets = (count,) if policy == "G1" else range(1, count + 1)
    for offset in offsets:
        for sign in (-1, 1):
            price = anchor + sign * offset * terms.tick
            trigger_zone(policy, anchor, price)
            name = f"grid/{sign}/{offset}/"
            try:
                marked = project(terms, state, sources, Event(name + "mark", "mark", price))
            except ValueError:
                continue
            for route in reversal_routes(
                terms, marked.after, marked.remainder,
                gross_cap=gross_cap, net_cap=net_cap, drawdown_cap=drawdown_cap,
                peak=max(peak, state.ledger.wealth, marked.after.ledger.wealth),
                max_events=max_events, prefix=name,
            ):
                after = route[-1].after
                worst, _ = adverse_envelope(after, adverse_distance)
                slippage_free_loss = abs(after.ledger.net) * terms.point_value * adverse_distance
                route_peak = max(peak, state.ledger.wealth, marked.after.ledger.wealth,
                                 *(r.after.ledger.wealth for r in route))
                if (grid_be_pass(worst, terms.tick) and
                        route_peak - after.ledger.wealth + slippage_free_loss <= drawdown_cap):
                    yield price, marked, route
