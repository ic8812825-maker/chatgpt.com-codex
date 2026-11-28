from dataclasses import dataclass

from .errors import ContractError
from .exact_units import integer


@dataclass(frozen=True)
class LotPair:
    main: int
    compensation: int

    def __post_init__(self):
        integer(self.main, "main")
        integer(self.compensation, "compensation")
        if not 100 <= self.main <= 150 or not 50 <= self.compensation < self.main:
            raise ContractError("lot pair outside the normative grid")

    @property
    def net(self):
        return self.main - self.compensation

    @property
    def gross(self):
        return self.main + self.compensation

    @property
    def nominal_cost(self):
        return 4 * self.gross + 400


def all_pairs():
    return tuple(LotPair(m, h) for m in range(100, 151) for h in range(50, m))


def cheapest_pair(net):
    if not 1 <= integer(net, "net") <= 100:
        raise ContractError("net outside the normative grid")
    compensation = max(50, 100 - net)
    return LotPair(compensation + net, compensation)
