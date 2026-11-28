from enum import IntEnum
from fractions import Fraction

from .errors import ContractError


class Direction(IntEnum):
    BUY = 1
    SELL = -1


def exact(value, name="value"):
    if type(value) not in (int, Fraction):
        raise ContractError(f"{name} must be an integer or Fraction")
    return Fraction(value)


def integer(value, name="value"):
    if type(value) is not int:
        raise ContractError(f"{name} must be an integer")
    return value


def nonnegative(value, name="cost"):
    value = exact(value, name)
    if value < 0:
        raise ContractError(f"{name} must be nonnegative")
    return value


def lot_units(value):
    if integer(value, "lot units") <= 0:
        raise ContractError("lot units must be positive")
    return value


def strict_ratio(numerator, denominator, bound=600):
    denominator = exact(denominator, "denominator")
    if denominator <= 0:
        raise ContractError("denominator must be positive")
    return exact(numerator) < exact(bound) * denominator
