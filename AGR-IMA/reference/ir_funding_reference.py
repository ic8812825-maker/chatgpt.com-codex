from fractions import Fraction

from ._ir_exact import rational


def funding_total(events):
    """Events are (identifier, market_pnl, fill_adjustment, cash_cost)."""
    seen = set()
    total = Fraction(0)
    for identifier, market, execution, cost in events:
        cost = rational(cost)
        if not identifier or identifier in seen or cost < 0:
            raise ValueError("invalid or repeated economic event")
        seen.add(identifier)
        total += rational(market) + rational(execution) - cost
    return total


def deficit_after(deficit, loss, extra_events):
    return rational(deficit) + rational(loss) - funding_total(extra_events)
