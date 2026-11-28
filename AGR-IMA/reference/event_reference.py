"""Independent plain-tuple event valuation from leg cash flows."""

from fractions import Fraction


def equity(start, closed, live, mark, charges):
    gross = sum(units * (Fraction(fill) - Fraction(entry)) for units, entry, fill in closed)
    floating = sum(units * (Fraction(mark) - Fraction(entry)) for units, entry in live)
    return Fraction(start) + gross + floating - sum(charges)


def event_delta(start, before, after):
    """Each observation contains closed legs, live legs, mark, charges, estimates."""
    def coordinates(observation):
        closed, live, mark, charges, estimates = observation
        amount = equity(start, closed, live, mark, charges)
        return amount, amount - sum(estimates)
    base_e, base_w = coordinates(before)
    final_e, final_w = coordinates(after)
    return final_e - base_e, final_w - base_w
