"""Solve a target using changes in marked wealth at two observations."""

from fractions import Fraction


def target_at(current, after_one, target):
    if current == after_one:
        return Fraction(0) if current == target else None
    weight = Fraction(target - current) / Fraction(after_one - current)
    return weight


def grid_reaches(current, per_tick, target, maximum_ticks):
    return next((tick for tick in range(maximum_ticks + 1)
                 if current + tick * per_tick >= target), None)
