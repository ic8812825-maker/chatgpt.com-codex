from dataclasses import dataclass
from ._ir_exact import rational

from .ir_asymmetric_geometry import nominal_rows


@dataclass(frozen=True)
class State:
    deficit: int
    drawdown: int
    remaining: int
    previous_loss: int | None = None


def violations(state, row, *, drawdown_cap=None, price_step=1, be_limit=600,
               grid_be=False, reachable_f=True, route_valid=True):
    main, hedge, adverse, favorable, cost, loss, gain = row
    adverse, favorable, cost, loss, gain = map(rational, (adverse, favorable, cost, loss, gain))
    deficit, drawdown, remaining = map(rational, (state.deficit, state.drawdown, state.remaining))
    prior = None if state.previous_loss is None else rational(state.previous_loss)
    if drawdown_cap is not None:
        drawdown_cap = rational(drawdown_cap)
    q = main - hedge
    if type(main) is not int or type(hedge) is not int or not 100 <= main <= 150 or not 50 <= hedge < main:
        return ("lot_grid",)
    price_step, be_limit = map(rational, (price_step, be_limit))
    if price_step <= 0 or be_limit <= 0:
        raise ValueError("positive grid and BE limit required")
    cap = be_limit
    if grid_be:
        step = price_step
        from math import ceil
        cap = (ceil(cap / step) - 1) * step
    owned = adverse * q + cost
    aggregate = max(0, adverse * q + deficit + cost)
    threshold = cap * q
    check_be = (lambda value: value > threshold) if grid_be else (lambda value: value >= threshold)
    checks = (
        ("distance_grid", min(adverse, favorable) <= 0 or adverse % price_step or favorable % price_step),
        ("cost_identity", cost != 4*(main+hedge)+400 or loss != cost+q*adverse or gain != q*favorable-cost),
        ("prior_loss", prior is not None and loss > prior),
        ("budget", loss > remaining),
        ("drawdown", drawdown < 0 or (drawdown_cap is not None and drawdown + loss > drawdown_cap)),
        ("recovery", gain < deficit),
        ("OWN_BE", check_be(owned)),
        ("AGGREGATE_BE", check_be(aggregate)),
        ("geometry", not reachable_f),
        ("route", not route_valid),
    )
    return tuple(name for name, fails in checks if fails)


def frontier(state, *, drawdown_cap=None, grid_be=False, reachable_f=None):
    """Nominal frontier for the simultaneous route and one completed step."""
    nondominated = {}
    for row in nominal_rows(full=reachable_f is not None):
        if violations(state, row, drawdown_cap=drawdown_cap, grid_be=grid_be,
                      reachable_f=True if reachable_f is None else reachable_f(row)):
            continue
        _, _, _, favorable, cost, loss, gain = row
        # For fixed state, projected peak drawdown is D+L and K is increasing in G.
        score = (loss, cost, favorable, -gain)
        if any(other != score and all(a <= b for a, b in zip(other, score))
               for other in nondominated):
            continue
        for other in tuple(nondominated):
            if other != score and all(a <= b for a, b in zip(score, other)):
                del nondominated[other]
        nondominated.setdefault(score, []).append(row)
    return tuple(row for score in sorted(nondominated) for row in nondominated[score])
