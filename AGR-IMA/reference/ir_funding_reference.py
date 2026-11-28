from fractions import Fraction


def funding_total(events):
    """Events are (identifier, market_pnl, fill_adjustment, cash_cost)."""
    seen = set()
    total = Fraction(0)
    for identifier, market, execution, cost in events:
        cost = Fraction(cost)
        if not identifier or identifier in seen or cost < 0:
            raise ValueError("invalid or repeated economic event")
        seen.add(identifier)
        total += Fraction(market) + Fraction(execution) - cost
    return total


def deficit_after(deficit, loss, extra_events):
    return Fraction(deficit) + Fraction(loss) - funding_total(extra_events)
