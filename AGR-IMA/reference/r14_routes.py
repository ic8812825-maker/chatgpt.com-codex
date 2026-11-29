"""Finite-grid R14 route candidates. All projected records are hypothetical."""
from fractions import Fraction as F

from .r9_ledger import exact
from .r14_journal import Event, project


def executions(state, gross_cap):
    """Enumerate close sizes and new signed legs on the 0.01-lot grid."""
    for leg in state.ledger.legs:
        for units in range(1, int(100 * abs(leg.lots)) + 1):
            yield "close", F(units, 100), leg.id
    if len(state.ledger.legs) < 5:
        occupied = {leg.id for leg in state.ledger.legs}
        leg_id = next(f"candidate-{i}" for i in range(1, 6) if f"candidate-{i}" not in occupied)
        for units in range(1, int(100 * (gross_cap - state.ledger.gross)) + 1):
            for sign in (-1, 1):
                yield "open", F(sign * units, 100), leg_id


def reversal_routes(terms, state, sources, *, gross_cap, net_cap, drawdown_cap,
                    peak, max_events, prefix="search/"):
    """Enumerate safe projections to first opposite Net at this fixed mark.

    The caller supplies a canonical checkpoint and unused event namespace.
    FLAT prefixes are included and reset only the projected OWN basis.
    Bounds apply to all projected fills, including transient exposures.
    """
    exact(gross_cap, net_cap, drawdown_cap, peak)
    if min(gross_cap, net_cap, drawdown_cap) < 0 or type(max_events) is not int or max_events < 1:
        raise ValueError("invalid search limits")
    initial_net = state.ledger.net
    if not initial_net:
        raise ValueError("signed initial net required")
    peak = max(peak, state.ledger.wealth)

    def visit(basket, remaining, high, path):
        if len(path) == max_events:
            return
        for kind, value, leg in executions(basket, gross_cap):
            event = Event(f"{prefix}{len(path)}", kind, value, leg)
            try:
                step = project(terms, basket, remaining, event)
            except ValueError:
                continue
            after = step.after.ledger
            new_high = max(high, after.wealth)
            if (after.gross > gross_cap or abs(after.net) > net_cap
                    or new_high - after.wealth > drawdown_cap):
                continue
            route = path + (step,)
            if after.net * initial_net < 0:
                yield route
            else:
                yield from visit(step.after, step.remainder, new_high, route)

    ledger = state.ledger
    if ledger.gross <= gross_cap and abs(initial_net) <= net_cap and peak - ledger.wealth <= drawdown_cap:
        yield from visit(state, sources, peak, ())


def route_families(route):
    """Tag overlapping architectures by observable properties of a route."""
    first = route[0].before.ledger
    sign = 1 if first.net > 0 else -1
    tags = {"M8"}
    if all(r.event.kind == "close" for r in route) and any(
        r.event.kind == "close" and any(
            leg.id == r.event.leg_id and sign * leg.lots > 0 for leg in r.before.ledger.legs
        ) for r in route
    ):
        tags.add("M1")
    if all(r.event.kind == "open" and sign * r.event.value < 0 for r in route):
        tags.add("M2")
    uninterrupted = set(first.legs)
    for record in route:
        uninterrupted = {old for old in uninterrupted if any(
            new.id == old.id and new.entry == old.entry for new in record.after.ledger.legs
        )}
    if any(leg.lots * (first.mark - leg.entry) > 0 for leg in uninterrupted):
        tags.add("M3")
    maximum = max(len(first.legs), *(len(r.after.ledger.legs) for r in route))
    if maximum >= 3:
        tags.add(f"M{min(maximum, 5) + 1}")
    if any(r.event.kind == "open" for r in route) and any(
        r.event.kind == "close" for r in route
    ) and any(r.uses for r in route):
        tags.add("M7")
    return frozenset(tags)
