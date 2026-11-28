from dataclasses import dataclass, replace
from enum import Enum

from .errors import ContractError
from .exact_units import Direction, exact, lot_units


class Role(Enum):
    MAIN = "MAIN"
    COMPENSATION = "COMPENSATION"


class PositionStatus(Enum):
    OPEN = "OPEN"
    CLOSED = "CLOSED"


@dataclass(frozen=True)
class Position:
    identifier: str
    role: Role
    direction: Direction
    units: int
    entry: object
    mark: object
    basket: str
    status: PositionStatus = PositionStatus.OPEN

    def __post_init__(self):
        if not all(isinstance(value, str) and value for value in (self.identifier, self.basket)):
            raise ContractError("position and basket identifiers are required")
        if not isinstance(self.role, Role) or not isinstance(self.direction, Direction):
            raise ContractError("invalid role or direction")
        if not isinstance(self.status, PositionStatus):
            raise ContractError("invalid position status")
        lot_units(self.units)
        object.__setattr__(self, "entry", exact(self.entry, "entry"))
        object.__setattr__(self, "mark", exact(self.mark, "mark"))

    @property
    def exposure(self):
        return int(self.direction) * self.units

    def value_at(self, price):
        return self.exposure * (exact(price, "price") - self.entry)

    def marked(self, price):
        return replace(self, mark=price)


def open_positions(positions):
    positions = tuple(positions)
    if any(not isinstance(p, Position) or p.status is not PositionStatus.OPEN for p in positions):
        raise ContractError("expected open positions")
    if len({p.identifier for p in positions}) != len(positions):
        raise ContractError("duplicate position identifier")
    return positions


def value(positions, price):
    price = exact(price, "price")
    return sum((p.value_at(price) for p in open_positions(positions)), exact(0))


def exposure(positions):
    positions = open_positions(positions)
    return sum(p.exposure for p in positions), sum(p.units for p in positions)
