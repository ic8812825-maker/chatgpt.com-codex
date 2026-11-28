from dataclasses import dataclass
from enum import Enum
from math import ceil

from .cost_model import CostBoundary
from .errors import ContractError
from .exact_units import exact, nonnegative, strict_ratio
from .lot_space import LotPair


class Basis(Enum):
    OWN_BE = "OWN_BE"
    AGGREGATE_BE = "AGGREGATE_BE"
    CYCLE_BE = "CYCLE_BE"
    PEAK_RECOVERY_BE = "PEAK_RECOVERY_BE"


class Mode(Enum):
    BE_OPEN_ONLY = "BE_OPEN_ONLY"
    BE_FULL_ADVERSE_SEGMENT = "BE_FULL_ADVERSE_SEGMENT"
    BE_FULL_BIDIRECTIONAL_STRESS = "BE_FULL_BIDIRECTIONAL_STRESS"


class Reach(Enum):
    ALREADY_REACHED = "ALREADY_REACHED"
    REACHABLE = "REACHABLE"
    UNREACHABLE = "UNREACHABLE"


@dataclass(frozen=True)
class BreakEven:
    signed: object
    distance: object
    grid_distance: object
    reach: Reach

    def below(self, limit=600):
        distance = self.distance if self.grid_distance is None else self.grid_distance
        if distance is None:
            return False
        return strict_ratio(distance.numerator, distance.denominator, limit)


def solve(deficit, exposure, step=None):
    deficit = exact(deficit, "deficit")
    exposure = nonnegative(exposure, "favorable exposure")
    if step is not None:
        step = exact(step, "price step")
        if step <= 0:
            raise ContractError("price step must be positive")
    if exposure == 0 and deficit > 0:
        return BreakEven(None, None, None, Reach.UNREACHABLE)
    signed = deficit / exposure if exposure else exact(0) if deficit == 0 else None
    distance = max(exact(0), signed) if signed is not None else exact(0)
    grid = None if step is None else step * ceil(distance / step)
    reach = Reach.ALREADY_REACHED if deficit <= 0 else Reach.REACHABLE
    return BreakEven(signed, distance, grid, reach)


def for_basis(ledger, basis, exposure, *, own_result=None, cycle_base=None, step=None):
    if basis is Basis.OWN_BE:
        deficit = -exact(own_result, "net basket result")
    elif basis is Basis.AGGREGATE_BE:
        deficit = ledger.deficit
    elif basis is Basis.CYCLE_BE:
        deficit = exact(cycle_base, "cycle base") - ledger.wealth
    elif basis is Basis.PEAK_RECOVERY_BE:
        deficit = ledger.drawdown
    else:
        raise ContractError("unsupported break-even basis")
    return solve(deficit, exposure, step)


def modeled_marks(mode):
    if mode is Mode.BE_OPEN_ONLY:
        return (0,)
    if mode is Mode.BE_FULL_ADVERSE_SEGMENT:
        return (0, -300)
    if mode is Mode.BE_FULL_BIDIRECTIONAL_STRESS:
        return (0, -300, 300)
    raise ContractError("unsupported break-even mode")


def nominal_be(deficit, pair, mode, *, cost_already_in_deficit=None, boundary=None, step=None):
    if not isinstance(pair, LotPair):
        raise ContractError("nominal BE requires a valid lot pair")
    if cost_already_in_deficit is not None and type(cost_already_in_deficit) is not bool:
        raise ContractError("cost attribution flag must be boolean")
    if boundary is not None:
        if not isinstance(boundary, CostBoundary):
            raise ContractError("invalid nominal deficit boundary")
        if cost_already_in_deficit is not None and cost_already_in_deficit != boundary.includes_current_cost:
            raise ContractError("conflicting cost boundaries")
        cost_already_in_deficit = boundary.includes_current_cost
    deficit = exact(deficit)
    own = pair.nominal_cost
    aggregate = deficit if cost_already_in_deficit else deficit + own
    return tuple(
        (solve(own - pair.net * x, pair.net, step),
         solve(aggregate - pair.net * x, pair.net, step))
        for x in modeled_marks(mode)
    )
