"""Independent valuation by the opening and closing price of each leg."""

from fractions import Fraction


def completed_legs(legs):
    total = Fraction(0)
    for side, units, opened, closed in legs:
        signed_units = units if side == "BUY" else -units
        total += signed_units * Fraction(closed)
        total -= signed_units * Fraction(opened)
    return total


def fixed_moves(anchor, direction, count):
    anchors = (0, 300) if anchor == 0 else (300, 0)
    signs = (direction, -direction)
    return tuple(
        "F" if signs[i % 2] * (anchors[1 - i % 2] - anchors[i % 2]) > 0 else "A"
        for i in range(count)
    )
