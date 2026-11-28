"""Independent cash-flow representation using plain tuples."""

from fractions import Fraction


def marked_cash_flow(legs, mark):
    """Legs contain signed units and opening prices."""
    inventory = sum(units for units, _ in legs)
    opening_cash = -sum(units * Fraction(entry) for units, entry in legs)
    return opening_cash + inventory * Fraction(mark)


def liquidation(start, closed, opened, mark, expenses, pending):
    """Closed legs contain signed units, opening price and closing price."""
    entry_cash = -sum(size * Fraction(entry) for size, entry, _ in closed)
    exit_cash = sum(size * Fraction(exit_price) for size, _, exit_price in closed)
    return start + entry_cash + exit_cash + marked_cash_flow(opened, mark) - sum(expenses) - sum(pending)
