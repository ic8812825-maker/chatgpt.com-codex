from dataclasses import dataclass
from enum import Enum

from .errors import ContractError
from .exact_units import Direction, exact, integer
from .position import exposure


class Outcome(Enum):
    A = "A"
    F = "F"


class Model(Enum):
    FIXED = "MODEL-FIXED"
    ABSTRACT_AF = "MODEL-ABSTRACT-AF"
    ADAPTIVE_DIRECTION = "MODEL-ADAPTIVE-DIRECTION"
    VARIABLE_ANCHORS = "MODEL-VARIABLE-ANCHORS"
    INTRASEGMENT = "MODEL-INTRASEGMENT"
    COUNTERFACTUAL = "MODEL-COUNTERFACTUAL"


def fixed_outcome(anchor, direction):
    anchor = exact(anchor, "anchor")
    if anchor not in (0, 300) or not isinstance(direction, Direction):
        raise ContractError("fixed geometry requires anchor 0 or 300 and a direction")
    return Outcome.F if direction * (300 - 2 * anchor) > 0 else Outcome.A


@dataclass(frozen=True)
class PriceInterval:
    start: object
    end: object
    net: int

    def __post_init__(self):
        object.__setattr__(self, "start", exact(self.start))
        object.__setattr__(self, "end", exact(self.end))
        integer(self.net, "net")

    @property
    def gross_pnl(self):
        return self.net * (self.end - self.start)


def interval_at(ledger, end):
    net, _ = exposure(ledger.positions)
    return PriceInterval(ledger.mark, end, net)


def integral(intervals):
    intervals = tuple(intervals)
    if any(left.end != right.start for left, right in zip(intervals, intervals[1:])):
        raise ContractError("intervals must form a continuous price trace")
    return sum((interval.gross_pnl for interval in intervals), exact(0))


def reachable_outcomes(model, anchor=None, direction=None):
    if model is Model.FIXED:
        return (fixed_outcome(anchor, direction),)
    if model is Model.ABSTRACT_AF:
        return (Outcome.A, Outcome.F)
    raise ContractError("no reachable outcomes specified for this model")
